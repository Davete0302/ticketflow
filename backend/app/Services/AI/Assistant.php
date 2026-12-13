<?php

namespace App\Services\AI;

use App\Models\AiRecommendation;
use App\Models\AiRequest;
use App\Models\KnowledgeArticle;
use App\Models\Ticket;
use App\Models\User;
use App\Services\Access;
use App\Services\Realtime;
use App\Services\TicketService;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class Assistant
{
    public function __construct(private Context $context) {}

    public function enqueue(User $u, ?Ticket $ticket, string $op, array $data = []): AiRequest
    {
        $this->context->authorize($u, $ticket, $op);

        return DB::transaction(function () use ($u, $ticket, $op, $data) {
            DB::table('ai_settings')->where('id', 1)->lockForUpdate()->first();
            $s = Settings::get();
            abort_unless($s['enabled'] && ! empty($s['features'][$op]), 503);
            if ($s['provider'] === 'cloud') {
                abort_unless($s['cloud_enabled'] && $s['cloud_consent'], 403);
            }
            $existing = AiRequest::where('user_id', $u->id)->where('ticket_id', $ticket?->id)->where('operation', $op)->whereIn('status', ['pending','processing'])->where('expires_at','>',now())->first();
            if ($existing) return $existing;
            $s['comprehensive'] = $op === 'classify' && !empty($data['comprehensive']);
            $s['automatic'] = !empty($data['automatic']);
            $start = now()->utc()->startOfDay();
            $all = AiRequest::where('created_at', '>=', $start);
            abort_if((clone $all)->count() >= $s['global_daily'] || (clone $all)->where('user_id', $u->id)->count() >= $s['per_user_daily'], 429);
            abort_if(AiRequest::where('status', 'pending')->count() >= 100, 429);
            Settings::providerUrl($s['provider'], true);
            if ($s['provider'] === 'cloud') {
                abort_if((clone $all)->where('provider', 'cloud')->count() >= $s['cloud_daily_requests'], 429);
                $reserve = ($s['context_chars'] * 4 + 12000) * $s['input_price_per_million'] / 1000000 + $s['output_tokens'] * $s['output_price_per_million'] / 1000000;
                abort_if((clone $all)->where('provider', 'cloud')->sum('cost_reserve') + $reserve > $s['cloud_daily_budget'], 429);
            }
            $r = AiRequest::create(['user_id' => $u->id, 'ticket_id' => $ticket?->id, 'operation' => $op, 'provider' => $s['provider'], 'model' => $s['model'], 'prompt_id' => $op.'-v1', 'ticket_version' => $ticket?->version, 'status' => 'pending', 'question' => isset($data['question']) ? Context::clean($data['question'], 1000) : null, 'reply_style' => $data['style'] ?? null, 'limits' => $s, 'cost_reserve' => $reserve ?? null, 'next_dispatch_at' => now(), 'expires_at' => now()->addMinutes(10)]);
            AiRecommendation::where('review_status', 'pending_review')->whereIn('request_id', AiRequest::where('user_id', $u->id)->where('operation', $op)->where('ticket_id', $ticket?->id)->whereKeyNot($r->id)->select('id'))->update(['review_status' => 'superseded', 'updated_at' => now()]);
            Realtime::ai([$u->id]);

            return $r;
        }, 3);
    }

    public function automatic(User $creator, Ticket $ticket): void
    {
        $settings = Settings::get();
        if (empty($settings['auto_analyze']) || !$settings['enabled'] || $settings['provider'] !== 'ollama' || empty($settings['features']['classify'])) return;
        $candidates = collect([$creator]);
        if ($ticket->assignee_id) $candidates->push(User::find($ticket->assignee_id));
        $candidates = $candidates->merge(User::where('active', true)->where('must_change_password', false)->where('role_id',DB::table('roles')->where('code','administrator')->value('id'))->limit(5)->get())->filter()->unique('id');
        foreach ($candidates as $candidate) {
            try { $this->context->authorize($candidate,$ticket,'classify'); }
            catch (\Symfony\Component\HttpKernel\Exception\HttpExceptionInterface) { continue; }
            $this->enqueue($candidate,$ticket,'classify',['comprehensive'=>true,'automatic'=>true]);
            return;
        }
    }

    public function claim(string $id): array
    {
        return DB::transaction(function () use ($id) {
            DB::table('ai_settings')->where('id', 1)->lockForUpdate()->first();
            $r = AiRequest::whereKey($id)->lockForUpdate()->firstOrFail();
            if ($r->status !== 'pending') {
                return ['run' => false];
            }$s = Settings::get();
            abort_unless($s['enabled'] && ! empty($s['features'][$r->operation]), 503);
            abort_if(AiRequest::where('status', 'processing')->count() >= $s['concurrency'], 429);
            abort_if($r->expires_at->isPast(), 409);
            if ($r->provider === 'cloud') {
                abort_unless($s['cloud_enabled'] && $s['cloud_consent'] && $s['provider'] === 'cloud', 403);
            }
            try { $data = $this->context->build($r); }
            catch (\Symfony\Component\HttpKernel\Exception\HttpExceptionInterface $error) {
                $r->update(['status'=>in_array($error->getStatusCode(),[403,404,409])?'expired':'failed','failure'=>$error->getStatusCode()===422?'context_limit':'scope_or_ticket_changed','completed_at'=>now()]);
                Realtime::ai([$r->user_id]);
                return ['run'=>false];
            }
            $limits = $r->limits;
            $r->fill(['status' => 'processing', 'started_at' => now(), 'expires_at' => now()->addSeconds($limits['timeout'] + 90), 'manifest' => $data['manifest']])->save();
            Realtime::ai([$r->user_id]);
            if ($r->operation === 'classify') {
                $data['instructions'] .= ' Evidence must be short verbatim quotations from ticket title/description or public comments. Use an empty evidence array when no exact quotation supports a claim; never quote category labels as ticket evidence.';
            }
            $messages = [['role' => 'system', 'content' => $data['instructions'].' Operation: '.$r->operation.'. Required JSON schema: '.json_encode($data['schema'])], ['role' => 'user', 'content' => json_encode(['untrusted_context' => $data['context']], JSON_UNESCAPED_UNICODE)]];
            $body = $r->provider === 'ollama' ? ['model' => $r->model, 'stream' => false, 'messages' => $messages, 'format' => $data['schema'], 'options' => ['temperature' => 0, 'num_ctx' => $limits['context_tokens'], 'num_predict' => $limits['output_tokens']], 'keep_alive' => '5m'] : ['model' => $r->model, 'messages' => $messages, 'max_tokens' => $limits['output_tokens'], 'temperature' => 0, 'response_format' => ['type' => 'json_schema', 'json_schema' => ['name' => 'ticketflow_recommendation', 'strict' => true, 'schema' => $data['schema']]]];

            return ['run' => true, 'request_id' => $r->id, 'provider' => $r->provider, 'url' => Settings::providerUrl($r->provider, true).($r->provider === 'ollama' ? '/api/chat' : '/chat/completions'), 'body' => $body, 'timeout_ms' => $limits['timeout'] * 1000];
        }, 3);
    }

    public function finish(string $id, array $data): array
    {
        return DB::transaction(function () use ($id, $data) {
            $r = AiRequest::whereKey($id)->lockForUpdate()->firstOrFail();
            if ($r->status !== 'processing') {
                return ['result' => 'duplicate_or_terminal'];
            }$reason = null;
            if ($r->expires_at->isPast()) {
                $reason = 'expired';
            } elseif (! Settings::get()['enabled']) {
                $reason = 'disabled';
            } else {
                try {
                    $current = $this->context->build($r);
                    abort_unless($this->context->sourcesAvailable(User::findOrFail($r->user_id), $r->manifest ?? []), 403);
                } catch (\Throwable) {
                    $reason = 'scope_or_ticket_changed';
                }
            }
            if (! $reason && ! empty($data['failure'])) {
                $reason = $data['failure'];
            }$output = $data['output'] ?? null;
            if (! $reason) {
                try {
                    abort_unless(is_array($output), 422);
                    Schema::validate($output, !empty($r->limits['comprehensive']) ? Schema::analysis($r->manifest ?? []) : Schema::for($r->operation, $r->manifest ?? []));
                    $allowed = $r->manifest['articles'] ?? [];
                    foreach ($output['citations'] ?? [] as $citation) {
                        abort_unless(collect($allowed)->contains(fn ($a) => $a['id'] === $citation['id'] && $a['version'] === $citation['version']), 422);
                    }
                    if ($r->operation === 'ask' && ! $allowed) {
                        $output = ['answer' => 'Insufficient Knowledge Base evidence: no matching published customer-facing article was found.', 'insufficient_evidence' => true, 'citations' => []];
                    }
                    if ($r->operation === 'ask' && ! $output['insufficient_evidence']) {
                        abort_unless(count($output['citations']) > 0, 422);
                    }
                    if ($r->operation === 'classify') {
                        $source = $current['context'];
                        $normalize = fn (string $text) => mb_strtolower(preg_replace('/\s+/u', ' ', trim($text)));
                        $text = $normalize(implode("\n", [...array_values($source['ticket'] ?? []), ...($source['comments'] ?? [])]));
                        foreach ($output['evidence'] as $quote) {
                            abort_unless($quote === '' || str_contains($text, $normalize($quote)), 422);
                        }
                    }
                } catch (\Throwable) {
                    $reason = 'invalid_output';
                }
            }
            if ($reason) {
                $r->status = in_array($reason, ['expired', 'scope_or_ticket_changed']) ? 'expired' : 'failed';
                $r->failure = $reason;
            } else {
                AiRecommendation::create(['request_id' => $id, 'result' => $output, 'review_status' => 'pending_review']);
                $r->status = 'completed';
                $r->expires_at = now()->addDay();
            }
            $r->completed_at = now();
            $r->duration_ms = max(0, (int) $r->started_at->diffInMilliseconds(now()));
            $r->input_tokens = $data['input_tokens'] ?? null;
            $r->output_tokens = $data['output_tokens'] ?? null;
            if ($r->provider === 'cloud' && $r->input_tokens !== null && $r->output_tokens !== null) {
                $r->estimated_cost = ($r->input_tokens * $r->limits['input_price_per_million'] + $r->output_tokens * $r->limits['output_price_per_million']) / 1000000;
            }
            $r->save();
            DB::table('ai_executions')->insert(['id' => (string) Str::uuid(), 'request_id' => $id, 'execution_id' => $data['execution_id'] ?? null, 'status' => $r->status, 'reason' => $reason, 'created_at' => now()]);
            Realtime::ai([$r->user_id]);

            return ['result' => $r->status];
        }, 3);
    }

    public function show(User $u, AiRequest $r): array
    {
        abort_unless($r->user_id === $u->id || !empty($r->limits['automatic']) && $u->staff(), 404);
        $ticket = $r->ticket_id ? Ticket::findOrFail($r->ticket_id) : null;
        $this->context->authorize($u, $ticket, $r->operation);
        $rec = AiRecommendation::where('request_id', $r->id)->first();
        $stale = ($ticket && $ticket->version !== $r->ticket_version) || ! $this->context->sourcesAvailable($u, $r->manifest ?? []);
        $result = $rec?->result;
        if ($stale) {
            $result = null;
        } elseif (isset($result['citations'])) {
            $result['references'] = collect($result['citations'])->map(fn ($a) => ['id' => $a['id'], 'version' => $a['version'], 'title' => KnowledgeArticle::find($a['id'])?->title])->all();
        }

        if ($result && $r->operation === 'ask' && !$stale) $result['suggested_articles'] = collect($r->manifest['articles'] ?? [])->map(fn($a)=>['id'=>$a['id'],'version'=>$a['version'],'title'=>KnowledgeArticle::find($a['id'])?->title])->all();
        return ['id' => $r->id, 'operation' => $r->operation, 'ticket_version' => $r->ticket_version, 'status' => $r->status, 'provider' => $r->provider, 'model' => $r->model, 'prompt_version' => $r->prompt_id, 'failure' => $r->failure, 'created_at' => $r->created_at->toISOString(), 'started_at' => $r->started_at?->toISOString(), 'expires_at' => $r->expires_at->toISOString(), 'processing_state' => $r->expires_at->isPast() && in_array($r->status, ['pending','processing']) ? 'expired' : ($r->status === 'pending' ? ($r->attempts > 0 ? 'waiting_for_automation' : 'queued') : $r->status), 'comprehensive' => !empty($r->limits['comprehensive']), 'stale' => $stale, 'recommendation' => $rec ? ['id' => $rec->id, 'review_status' => $stale && $rec->review_status === 'pending_review' ? 'superseded' : $rec->review_status, 'result' => $result] : null];
    }

    public function review(User $u, string $id, bool $accept, array $data): array
    {
        return DB::transaction(function () use ($u, $id, $accept, $data) {
            $rec = AiRecommendation::whereKey($id)->lockForUpdate()->firstOrFail();
            $r = AiRequest::findOrFail($rec->request_id);
            abort_unless($r->user_id === $u->id || !empty($r->limits['automatic']) && $u->staff(), 404);
            $u = Access::actor($u);
            $ticket = $r->ticket_id ? app(TicketService::class)->visible($u, $r->ticket_id, true) : null;
            $this->context->authorize($u, $ticket, $r->operation);
            abort_unless($rec->review_status === 'pending_review', 409);
            if ($accept) {
                abort_if($r->status !== 'completed' || $r->expires_at->isPast() || ($ticket && ($ticket->version !== $r->ticket_version || $ticket->version !== ($data['version'] ?? null))) || ! $this->context->sourcesAvailable($u, $r->manifest ?? []), 409);
                $result = $rec->result;
                $fields = $data['fields'] ?? [];
                if ($r->operation === 'classify') {
                    abort_if(array_diff($fields, !empty($r->limits['comprehensive']) ? ['category_id', 'priority', 'assignment'] : ['category_id', 'priority']), 422);
                    $assignment = in_array('assignment', $fields, true);
                    $fields = array_values(array_diff($fields, ['assignment']));
                    if ($fields) {
                        $values = ['version' => $ticket->version, 'title' => $ticket->title, 'description' => $ticket->description, 'category_id' => $ticket->category_id, 'priority' => $ticket->priority];
                        foreach ($fields as $field) {
                            abort_if($result[$field] === null, 422);
                            $values[$field] = $result[$field];
                        }app(TicketService::class)->edit($u, $ticket->id, $values);
                        $ticket->refresh();
                    }
                    if ($assignment) {
                        $candidate = collect($this->context->routing($u, $ticket))->firstWhere('id', $result['routing_id']);
                        abort_unless($candidate, 422);
                        if ($ticket->team_id || $ticket->assignee_id) abort_unless($data['confirm_assignment'] ?? false, 422);
                        app(TicketService::class)->assign($u,$ticket->id,['version'=>$ticket->version,'team_id'=>$candidate['team_id'],'assignee_id'=>$candidate['assignee_id']]);
                    }
                } elseif ($r->operation === 'routing') {
                    abort_unless($fields === ['assignment'], 422);
                    $candidate = collect($this->context->routing($u, $ticket))->firstWhere('id', $result['routing_id']);
                    abort_unless($candidate, 422);
                    if ($ticket->team_id || $ticket->assignee_id) {
                        abort_unless($data['confirm_assignment'] ?? false, 422);
                    }app(TicketService::class)->assign($u, $ticket->id, ['version' => $ticket->version, 'team_id' => $candidate['team_id'], 'assignee_id' => $candidate['assignee_id']]);
                } else {
                    abort_unless(! $fields, 422);
                }
            }
            $rec->fill(['review_status' => $accept ? 'accepted' : 'rejected', 'reviewer_id' => $u->id, 'reviewed_at' => now()])->save();
            DB::table('ai_reviews')->insert(['id' => (string) Str::uuid(), 'recommendation_id' => $id, 'reviewer_id' => $u->id, 'decision' => $rec->review_status, 'fields' => json_encode($data['fields'] ?? []), 'created_at' => now()]);
            Access::audit($u, 'ai_recommendation_reviewed', $u->id, ['recommendation_id' => $id, 'decision' => $rec->review_status]);
            Realtime::ai([$u->id]);

            return ['review_status' => $rec->review_status, 'draft' => $accept && $r->operation === 'reply' ? $rec->result['draft'] : null];
        }, 3);
    }
}
