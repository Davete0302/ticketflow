<?php

namespace App\Console\Commands;

use App\Models\AiRequest;
use App\Services\AI\Settings;
use App\Services\Automation\Signature;
use App\Services\Realtime;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

class DeliverAi extends Command
{
    protected $signature = 'ticketflow:deliver-ai {--limit=2}';

    protected $description = 'Dispatch bounded signed AI requests independently of Telegram automation';

    public function handle(): int
    {
        \Illuminate\Support\Facades\Cache::put('ticketflow.ai.dispatcher_heartbeat', now()->toIso8601String(), now()->addMinutes(2));
        $limit = filter_var($this->option('limit'), FILTER_VALIDATE_INT);
        if (! $limit || $limit < 1 || $limit > 10) {
            return 1;
        }
        foreach (AiRequest::whereIn('status', ['pending', 'processing'])->where('expires_at', '<', now())->limit(100)->get() as $r) {
            $r->update(['status' => 'expired', 'failure' => 'expired', 'completed_at' => now()]);
            DB::table('ai_executions')->insert(['id' => (string) Str::uuid(), 'request_id' => $r->id, 'status' => 'expired', 'reason' => 'expired', 'created_at' => now()]);
            Realtime::ai([$r->user_id]);
        }
        if (! Settings::get()['enabled'] || ! Signature::ready()) {
            $this->info('AI disabled or integration keys unavailable.');

            return 0;
        }
        $sent = 0;
        foreach (AiRequest::where('status', 'pending')->where('next_dispatch_at', '<=', now())->orderBy('created_at')->limit($limit)->get() as $candidate) {
            // Do not send work that the claim endpoint must reject for capacity.
            if (AiRequest::where('status', 'processing')->count() >= Settings::get()['concurrency']) break;
            $r = DB::transaction(function () use ($candidate) {
                $r = AiRequest::whereKey($candidate->id)->lockForUpdate()->first();
                if ($r->status !== 'pending' || $r->next_dispatch_at > now()->toDateTimeString()) {
                    return null;
                }if ($r->attempts >= 3) {
                    $r->update(['status' => 'failed', 'failure' => 'integration_failure', 'completed_at' => now()]);
                    Realtime::ai([$r->user_id]);

                    return null;
                }$r->update(['attempts' => $r->attempts + 1, 'next_dispatch_at' => now()->addMinutes(2)]);

                return $r;
            });
            if (! $r) {
                continue;
            }
            $path = '/webhook/ticketflow-ai-'.$r->operation;
            $body = json_encode(['request_id' => $r->id, 'operation' => $r->operation]);
            try {
                $response = Http::withHeaders(Signature::headers('POST', $path, $body))->connectTimeout(3)->timeout(10)->withoutRedirecting()->withBody($body, 'application/json')->post(rtrim(config('ai.n8n_url'), '/').$path);
                $ok = $response->successful() && $response->json('accepted') === true;
            } catch (\Throwable) {
                $ok = false;
            }
            if (! $ok) {
                AiRequest::whereKey($r->id)->where('status', 'pending')->update(['next_dispatch_at' => now()->addSeconds(min(60, 10 * 2 ** $r->attempts))]);
            }$sent++;
        }$this->info('AI dispatch attempts: '.$sent);

        return 0;
    }
}
