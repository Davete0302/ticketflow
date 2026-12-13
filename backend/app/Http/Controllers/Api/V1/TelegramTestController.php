<?php
namespace App\Http\Controllers\Api\V1;
use App\Http\Controllers\Controller;
use App\Services\Access;
use App\Services\Automation\Outbox;
use App\Services\Automation\Signature;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
class TelegramTestController extends Controller
{
    private function destination(string $id): array
    {
        foreach (Outbox::settings()['destinations'] as $d) {
            if ($d['id'] === $id && $d['enabled'] && $d['approved']) return $d;
        }
        abort(422, 'Choose an enabled, approved Telegram destination.');
    }
    public function send(Request $r)
    {
        Access::require($r->user(), 'settings.manage', true);
        $d = $r->validate(['destination_id' => 'required|string|max:40', 'confirmed' => 'required|accepted', 'request_id' => 'required|uuid']);
        abort_unless(Signature::ready(), 422, 'Configure integration signing first.');
        $this->destination($d['destination_id']);
        // Reserve durably outside the automatic outbox. A request is never retried.
        $id = $d['request_id'];
        $added = DB::table('automation_events')->insertOrIgnore(['id' => $id, 'dedup' => hash('sha256', 'telegram-test:'.$id), 'workflow' => 'telegram-test', 'type' => 'telegram.test', 'resource_id' => $r->user()->id, 'payload' => json_encode(['destination_id' => $d['destination_id']]), 'status' => 'test_reserved', 'attempts' => 1, 'attempt_limit' => 1, 'created_at' => now(), 'updated_at' => now()]);
        abort_unless($added, 409, 'This test was already requested. Check history; do not resend an uncertain delivery.');
        Access::audit($r->user(), 'telegram_test_requested', $id, ['destination_id' => $d['destination_id']]);
        $path = '/webhook/ticketflow-telegram-test';
        $body = json_encode(['test_id' => $id], JSON_UNESCAPED_SLASHES);
        $result = 'ambiguous';
        try {
            $response = Http::withHeaders(Signature::headers('POST', $path, $body))->connectTimeout(3)->timeout(20)->withoutRedirecting()->withBody($body, 'application/json')->post(rtrim(config('automation.n8n_url'), '/').$path);
            if ($response->successful() && $response->json('test_id') === $id && $response->json('delivered') === true) $result = 'succeeded';
            elseif ($response->status() === 404) $result = 'not_configured';
        } catch (\Throwable) { /* Delivery may have occurred: never retry automatically. */ }
        DB::table('automation_events')->where('id', $id)->update(['status' => $result === 'succeeded' ? 'delivered' : 'test_finished', 'last_result' => $result, 'updated_at' => now()]);
        DB::table('automation_executions')->insert(['id' => (string) Str::uuid(), 'event_id' => $id, 'workflow' => 'telegram-test', 'execution_id' => $id, 'status' => $result, 'attempt' => 1, 'created_at' => now()]);
        return ['result' => $result, 'message' => match ($result) { 'succeeded' => 'Telegram confirmed the test message. Check the selected chat.', 'not_configured' => 'Import and activate workflow 11 and select its Telegram credential in n8n.', default => 'Delivery could not be confirmed. Inspect n8n and the chat before attempting another test.' }];
    }
    public function claim(Request $r)
    {
        $d = $r->validate(['test_id' => 'required|uuid']);
        return DB::transaction(function () use ($d) {
            $row = DB::table('automation_events')->where('id', $d['test_id'])->where('workflow', 'telegram-test')->lockForUpdate()->first();
            abort_unless($row && $row->status === 'test_reserved' && now()->diffInSeconds($row->created_at, true) < 300, 409, 'Test expired or already claimed.');
            $destination = $this->destination(json_decode($row->payload, true)['destination_id']);
            DB::table('automation_events')->where('id', $row->id)->update(['status' => 'test_claimed', 'updated_at' => now()]);
            return ['test_id' => $row->id, 'chat_id' => $destination['chat_id'], 'text' => 'TicketFlow connection test. This explicitly confirmed test contains no ticket data.'];
        });
    }
}
