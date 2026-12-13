<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\AiRequest;
use App\Models\Ticket;
use App\Services\Access;
use App\Services\AI\Assistant;
use App\Services\AI\Context;
use App\Services\AI\Settings;
use App\Services\Realtime;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;

class AiController extends Controller
{
    public function __construct(private Assistant $assistant, private Context $context) {}

    private function admin(Request $r): void
    {
        Access::require($r->user(), 'settings.manage', true);
    }

    public function settings(Request $r)
    {
        $this->admin($r);

        return ['settings' => Settings::get(), 'endpoints' => ['ollama' => Settings::providerUrl('ollama'), 'container_ollama' => Settings::providerUrl('ollama', true), 'cloud' => Settings::providerUrl('cloud')]];
    }

    public function saveSettings(Request $r)
    {
        $this->admin($r);
        $d = $r->validate(['auto_analyze' => 'sometimes|boolean', 'version' => 'required|integer|min:1', 'enabled' => 'required|boolean', 'provider' => 'required|in:ollama,cloud', 'model' => 'required|string|regex:/^[a-zA-Z0-9_.:\/-]{1,100}$/', 'features' => 'required|array:classify,summary,reply,routing,ask,similar', 'features.*' => 'boolean', 'cloud_enabled' => 'required|boolean', 'cloud_consent' => 'required|boolean', 'per_user_daily' => 'required|integer|min:1|max:100', 'global_daily' => 'required|integer|min:1|max:1000', 'concurrency' => 'required|integer|min:1|max:4', 'context_chars' => 'required|integer|min:4000|max:16000', 'context_tokens' => 'required|integer|min:4096|max:16384', 'output_tokens' => 'required|integer|min:128|max:2000', 'timeout' => 'required|integer|min:30|max:180', 'cloud_daily_requests' => 'required|integer|min:1|max:20', 'cloud_daily_budget' => 'required|numeric|min:0|max:100', 'input_price_per_million' => 'required|numeric|min:0|max:1000', 'output_price_per_million' => 'required|numeric|min:0|max:1000']);

        return DB::transaction(function () use ($r, $d) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'settings.manage', true);
            $row = DB::table('ai_settings')->where('id', 1)->lockForUpdate()->firstOrFail();
            abort_unless((int) $row->version === $d['version'], 409);
            if ($d['provider'] === 'cloud' && $d['enabled']) {
                abort_unless($d['cloud_enabled'] && $d['cloud_consent'] && $d['cloud_daily_budget'] > 0 && $d['input_price_per_million'] > 0 && $d['output_price_per_million'] > 0, 422);
            }Settings::providerUrl($d['provider'], true);
            unset($d['version']);
            DB::table('ai_settings')->where('id', 1)->update(['configuration' => json_encode($d), 'version' => $row->version + 1, 'updated_at' => now()]);
            Access::audit($actor, 'ai_settings_updated', $actor->id, ['provider' => $d['provider'], 'enabled' => $d['enabled']]);

            return ['saved' => true];
        });
    }

    public function health(Request $r)
    {
        $this->admin($r);
        $heartbeat = \Illuminate\Support\Facades\Cache::get('ticketflow.ai.dispatcher_heartbeat');
        try { $n8n = Http::connectTimeout(2)->timeout(3)->withoutRedirecting()->get(rtrim(config('ai.n8n_url'),'/').'/healthz')->successful() ? 'available' : 'unavailable'; }
        catch (\Throwable) { $n8n = 'unavailable'; }
        $services = ['automation'=>$n8n,'dispatcher_last_seen_at'=>$heartbeat,'dispatcher'=>$heartbeat && \Carbon\CarbonImmutable::parse($heartbeat)->gt(now()->subSeconds(30))?'observed_recently':'not_observed_recently'];
        try {
            $response = Http::connectTimeout(2)->timeout(4)->withoutRedirecting()->get(Settings::providerUrl('ollama').'/api/tags');
            $models = collect($response->json('models', []))->pluck('name')->all();

            return [...$services, 'ollama' => $response->successful() ? 'available' : 'unavailable', 'selected_model_present' => in_array(Settings::get()['model'], $models, true), 'cloud' => 'not_probed', 'inference_verified' => false];
        } catch (\Throwable) {
            return ['ollama' => 'unavailable', 'cloud' => 'not_probed', 'inference_verified' => false];
        }
    }

    public function enqueue(Request $r, string $id, string $operation)
    {
        $operations = ['classify' => 'classify', 'summarize' => 'summary', 'suggest-reply' => 'reply', 'recommend-routing' => 'routing'];
        abort_unless(isset($operations[$operation]), 404);
        $data = $r->validate(['comprehensive' => 'sometimes|boolean', 'style' => 'nullable|in:professional,troubleshooting,information_request,resolution,follow_up']);
        $ticket = Ticket::findOrFail($id);
        $request = $this->assistant->enqueue($r->user(), $ticket, $operations[$operation], $data);

        return response()->json($this->assistant->show($r->user(), $request), 202);
    }

    public function ask(Request $r)
    {
        $d = $r->validate(['question' => 'required|string|min:3|max:1000']);
        $request = $this->assistant->enqueue($r->user(), null, 'ask', $d);

        return response()->json($this->assistant->show($r->user(), $request), 202);
    }

    public function similar(Request $r, string $id)
    {
        $t = Ticket::findOrFail($id);
        $this->context->authorize($r->user(), $t, 'similar');
        $s = Settings::get();
        abort_unless($s['enabled'] && ! empty($s['features']['similar']), 503);

        return ['tickets' => $this->context->similar($r->user(), $t), 'retrieval' => 'lexical; no AI inference or semantic scores'];
    }

    public function recommendations(Request $r, string $id)
    {
        $ticket = Ticket::findOrFail($id);
        $this->context->authorize($r->user(), $ticket, 'summary');

        return ['requests' => AiRequest::where('ticket_id', $id)->where(function ($q) use ($r, $ticket) { $q->where('user_id', $r->user()->id); if ($r->user()->staff() && app(\App\Policies\TicketPolicy::class)->staff($r->user(), $ticket)) $q->orWhere('limits->automatic', true); })->orderByDesc('created_at')->limit(15)->get()->map(fn ($row) => $this->assistant->show($r->user(), $row))];
    }

    public function show(Request $r, string $id)
    {
        return $this->assistant->show($r->user(), AiRequest::findOrFail($id));
    }

    public function cancel(Request $r, string $id)
    {
        return DB::transaction(function () use ($r, $id) {
            $row = AiRequest::whereKey($id)->lockForUpdate()->firstOrFail();
            $this->assistant->show($r->user(), $row);
            abort_unless(in_array($row->status, ['pending', 'processing']), 409);
            $row->update(['status' => 'cancelled', 'completed_at' => now()]);
            Realtime::ai([$row->user_id]);

            return ['cancelled' => true];
        });
    }

    public function review(Request $r, string $id, string $decision)
    {
        abort_unless(in_array($decision, ['accept', 'reject']), 404);
        $d = $r->validate(['version' => 'nullable|integer|min:1', 'fields' => 'present|array|max:3', 'fields.*' => 'in:priority,category_id,assignment', 'confirm_assignment' => 'sometimes|boolean']);

        return $this->assistant->review($r->user(), $id, $decision === 'accept', $d);
    }

    public function executions(Request $r)
    {
        $this->admin($r);
        $page = $r->validate(['page' => 'nullable|integer|min:0|max:10000'])['page'] ?? 0;

        return ['executions' => DB::table('ai_executions')->orderByDesc('created_at')->offset($page * 25)->limit(25)->get()];
    }

    public function usage(Request $r)
    {
        $this->admin($r);
        $q = AiRequest::where('created_at', '>=', now()->subDays(30));

        return ['window' => 'Last 30 days', 'totals' => (clone $q)->selectRaw('COUNT(*) as requests, AVG(duration_ms) as average_duration_ms, SUM(input_tokens) as input_tokens, SUM(output_tokens) as output_tokens, SUM(estimated_cost) as estimated_cost')->first(), 'statuses' => (clone $q)->selectRaw('status, COUNT(*) as total')->groupBy('status')->get(), 'features' => (clone $q)->selectRaw('operation, COUNT(*) as total')->groupBy('operation')->get(), 'providers' => (clone $q)->selectRaw('provider, model, COUNT(*) as total')->groupBy('provider', 'model')->limit(100)->get(), 'reviews' => DB::table('ai_recommendations')->where('created_at', '>=', now()->subDays(30))->selectRaw('review_status, COUNT(*) as total')->groupBy('review_status')->get(), 'cost_note' => 'Unavailable when usage/pricing is not reported. Configured price estimates and reservation budgets do not guarantee exact external billing.'];
    }

    public function claim(Request $r)
    {
        $d = $r->validate(['request_id' => 'required|uuid']);

        return $this->assistant->claim($d['request_id']);
    }

    public function complete(Request $r)
    {
        $d = $r->validate(['request_id' => 'required|uuid', 'output' => 'nullable|array', 'failure' => 'nullable|in:provider_unavailable,invalid_output,integration_failure', 'input_tokens' => 'nullable|integer|min:0|max:1000000', 'output_tokens' => 'nullable|integer|min:0|max:1000000', 'execution_id' => 'nullable|string|regex:/^[a-zA-Z0-9_-]{1,80}$/']);

        return $this->assistant->finish($d['request_id'],$d);
    }
}
