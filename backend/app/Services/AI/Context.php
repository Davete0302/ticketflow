<?php

namespace App\Services\AI;

use App\Models\AiRequest;
use App\Models\KnowledgeArticle;
use App\Models\Ticket;
use App\Models\User;
use App\Policies\KnowledgePolicy;
use App\Policies\TicketPolicy;
use App\Services\Access;
use App\Services\Automation\Outbox;
use Illuminate\Support\Facades\DB;

class Context
{
    public function authorize(User $u, ?Ticket $ticket, string $operation): void
    {
        Access::require($u, 'ai.use');
        abort_unless(! $u->must_change_password, 403);
        if ($ticket) {
            abort_unless(app(TicketPolicy::class)->view($u, $ticket), 404);
        }
        if (in_array($operation, ['classify', 'reply', 'routing'])) {
            abort_unless($ticket && $u->staff() && app(TicketPolicy::class)->staff($u, $ticket), 403);
            if ($operation === 'reply') {
                Access::require($u, 'tickets.respond');
            }
        }
        if ($operation === 'ask') {
            Access::require($u, 'kb.read');
        }
    }

    public static function clean(?string $s, int $limit = 2000): string
    {
        $s = mb_substr($s ?? '', 0, $limit);
        $s = preg_replace('/\b(?:password|passwd|secret|api[ _-]?key|token)\s*[:=]\s*\S+|\bBearer\s+\S+|\bsk-[A-Za-z0-9_-]+|\beyJ[A-Za-z0-9_.-]+/iu', '[REDACTED]', $s);

        return preg_replace('/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/iu', '[EMAIL REDACTED]', $s);
    }

    public function terms(string $text): array
    {
        preg_match_all('/[\pL\pN]{3,30}/u', mb_strtolower($text), $m);

        return array_slice(array_values(array_diff(array_unique($m[0]), ['the', 'and', 'this', 'that', 'with', 'have', 'from', 'please', 'ticket', 'issue', 'what', 'does', 'help', 'cannot', 'could'])), 0, 6);
    }

    public function articles(User $u, string $text, bool $publicOnly = false): array
    {
        $terms = $this->terms($text);
        if (! $terms) {
            return [];
        }
        // Generated drafts can be copied into public replies. Staff also use customer/public sources only.
        $q = app(KnowledgePolicy::class)->scope(KnowledgeArticle::query(), $u)->where('status', 'published')->whereIn('visibility', ['customer', 'public']);
        if ($publicOnly || $u->roleCode() === 'employee') {
            $q->where('visibility', 'public');
        }
        $q->where(function ($q) use ($terms) {
            foreach ($terms as $term) {
                $q->orWhere(fn ($b) => $b->where('title', 'like', '%'.$term.'%')->orWhere('summary', 'like', '%'.$term.'%')->orWhere('body', 'like', '%'.$term.'%'));
            }
        });

        return $q->orderByDesc('updated_at')->limit(3)->get()->map(fn ($a) => ['id' => $a->id, 'title' => self::clean($a->title, 200), 'version' => $a->version, 'excerpt' => self::clean($a->summary."\n".$a->body, 900)])->all();
    }

    public function routing(User $u, Ticket $t): array
    {
        $teams = DB::table('teams')->where('active', true);
        if ($u->roleCode() !== 'administrator') {
            $teams->whereIn('id', DB::table('team_members')->where('user_id', $u->id)->select('team_id'));
        }
        $result = [];
        $scope = app(TicketPolicy::class)->scope(Ticket::query(), $u);
        $rules = Outbox::settings()['rules'];
        foreach ($teams->orderBy('name')->limit(8)->get() as $team) {
            $result[] = ['id' => $team->id.':none', 'team_id' => $team->id, 'assignee_id' => null, 'team' => self::clean($team->name, 80), 'availability' => 'unavailable'];
            $agents = User::where('active', true)->where('must_change_password', false)->where('role_id', DB::table('roles')->where('code', 'support_agent')->value('id'))->whereIn('id', DB::table('team_members')->where('team_id', $team->id)->select('user_id'))->orderBy('id')->limit(3)->get();
            foreach ($agents as $agent) {
                $result[] = ['id' => $team->id.':'.$agent->id, 'team_id' => $team->id, 'assignee_id' => $agent->id, 'team' => self::clean($team->name, 80), 'unresolved_visible_workload' => (clone $scope)->where('assignee_id', $agent->id)->whereIn('status', ['open', 'in_progress', 'pending'])->count(), 'visible_resolved_in_category' => (clone $scope)->where('assignee_id', $agent->id)->where('category_id', $t->category_id)->whereIn('status', ['resolved', 'closed'])->count(), 'configured_rule_match' => collect($rules)->contains(fn ($r) => $r['enabled'] && $r['team_id'] === $team->id && (empty($r['type']) || $r['type'] === $t->type) && (empty($r['category_id']) || $r['category_id'] === $t->category_id) && (empty($r['priority']) || $r['priority'] === $t->priority) && (empty($r['assignee_id']) || $r['assignee_id'] === $agent->id)), 'availability' => 'unavailable'];
            }
            if (count($result) >= 20) {
                break;
            }
        }

return array_slice($result, 0, 20);
    }

    public function similar(User $u, Ticket $t): array
    {
        $terms = $this->terms($t->title);
        $q = app(TicketPolicy::class)->scope(Ticket::query(), $u)->whereKeyNot($t->id)->where('type', $t->type)->where(function ($q) use ($t, $terms) {
            $q->where('category_id', $t->category_id);
            foreach ($terms as $word) {
                $q->orWhere('title', 'like', '%'.$word.'%')->orWhere('description', 'like', '%'.$word.'%');
            }
        });

        return $q->orderByDesc('updated_at')->limit(5)->get()->map(function ($row) {
            $resolution = DB::table('ticket_activity')->where('ticket_id', $row->id)->where('action', 'status_changed')->where('visibility', 'public')->where('new_values_json->status', 'resolved')->orderByDesc('occurred_at')->value('description');

            return ['id' => $row->id, 'reference' => $row->reference, 'issue' => self::clean($row->title, 200), 'resolution' => $resolution ? self::clean($resolution, 500) : null, 'explanation' => 'Same ticket type and a category or lexical keyword match; no semantic similarity score.', 'link' => '/tickets/'.$row->id];
        })->all();
    }

    public function build(AiRequest $r): array
    {
        $u = User::findOrFail($r->user_id);
        $t = $r->ticket_id ? Ticket::findOrFail($r->ticket_id) : null;
        $this->authorize($u, $t, $r->operation);
        if ($t) {
            abort_unless($t->version === $r->ticket_version, 409);
        }
        $context = ['audience' => 'public-facing; internal notes and internal articles excluded', 'question' => self::clean($r->question, 1000)];
        $manifest = ['articles' => [], 'categories' => [], 'routing' => []];
        if ($t) {
            $context['ticket'] = $t->only(['title', 'description', 'type', 'priority', 'status']);
            $context['ticket']['title'] = self::clean($t->title, 200);
            $context['ticket']['description'] = self::clean($t->description, 3000);
            $context['comments'] = DB::table('comments')->where('ticket_id', $t->id)->where('visibility', 'public')->orderByDesc('created_at')->limit(6)->pluck('body')->reverse()->map(fn ($b) => self::clean($b, 400))->values()->all();
        }
        if (in_array($r->operation, ['reply', 'ask', 'summary'])) {
            $context['articles'] = $this->articles($u, $r->question ?? $t->title, $t && $t->type === 'internal_it');
            $manifest['articles'] = array_map(fn ($a) => ['id' => $a['id'], 'version' => $a['version']], $context['articles']);
        }
        if ($r->operation === 'classify') {
            $context['categories'] = DB::table('categories')->where('active', true)->whereIn('ticket_type', [$t->type, 'both'])->orderBy('name')->limit(30)->get(['id', 'name', 'ticket_type'])->all();
            $manifest['categories'] = array_map(fn ($v) => $v->id, $context['categories']);
        }
        if ($r->operation === 'routing' || !empty($r->limits['comprehensive'])) {
            $context['routing_candidates'] = $this->routing($u, $t);
            $manifest['routing'] = $context['routing_candidates'];
        }
        $context['reply_style'] = $r->reply_style;
        $schema = !empty($r->limits['comprehensive']) ? Schema::analysis($manifest) : Schema::for($r->operation, $manifest);
        $settings = Settings::get();
        abort_if(strlen(json_encode($context)) > $settings['context_chars'], 422);

        return ['context' => $context, 'manifest' => $manifest, 'schema' => $schema, 'instructions' => DB::table('ai_prompts')->where('id', $r->prompt_id)->value('instructions').(!empty($r->limits['comprehensive']) ? ' Provide one compact analysis including a short issue summary, category, priority, urgency indicators and eligible routing recommendation. Never invent a candidate. Evidence must quote ticket text exactly; use an empty evidence list if none is reliable.' : '')];
    }

    public function sourcesAvailable(User $u, array $manifest): bool
    {
        foreach ($manifest['articles'] ?? [] as $a) {
            $q = app(KnowledgePolicy::class)->scope(KnowledgeArticle::query(),$u)->whereKey($a['id'])->where('version',$a['version'])->where('status','published')->whereIn('visibility',['customer', 'public']);
            if (! $q->exists()) {
                return false;
            }
        }

return true;
    }
}
