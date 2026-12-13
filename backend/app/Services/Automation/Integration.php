<?php

namespace App\Services\Automation;

use App\Models\Ticket;
use App\Models\User;
use App\Services\TicketService;
use Carbon\CarbonImmutable as Time;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class Integration
{
    public const RESULTS = ['succeeded', 'skipped', 'duplicate_event', 'invalid_event', 'authentication_failure', 'temporary_network_failure', 'external_service_failure', 'business_rule_rejection', 'ambiguous'];

    public function event(string $id, string $workflow): object
    {
        $row = DB::table('automation_events')->where('id', $id)->where('workflow', $workflow)->firstOrFail();
        abort_unless(! empty(Outbox::settings()['workflows'][$workflow]), 403);

        return $row;
    }

    public function rules(Ticket $t): array
    {
        if ($t->assignee_id || $t->team_id || ! in_array($t->status, ['open', 'in_progress', 'pending']) || DB::table('ticket_activity')->where('ticket_id', $t->id)->where('action', 'assigned')->exists()) {
            return [];
        }
        $rules = [];
        foreach (Outbox::settings()['rules'] as $rule) {
            if (! $rule['enabled']) {
                continue;
            }foreach (['type', 'category_id', 'priority'] as $key) {
                if (! empty($rule[$key]) && $rule[$key] !== $t->$key) {
                    continue 2;
                }
            }if (! DB::table('teams')->where('id', $rule['team_id'])->where('active', true)->exists()) {
                continue;
            }
            if (! empty($rule['assignee_id'])) {
                $u = User::find($rule['assignee_id']);
                if (! $u || ! $u->active || $u->must_change_password || $u->roleCode() !== 'support_agent' || ! DB::table('team_members')->where('team_id', $rule['team_id'])->where('user_id', $u->id)->exists()) {
                    continue;
                }
            }
            $rules[] = $rule;
        }usort($rules, fn ($a, $b) => [$a['order'], $a['id']] <=> [$b['order'], $b['id']]);

        return $rules;
    }

    public function assertDestination(Ticket $ticket, array $data): void
    {
        abort_unless(Outbox::settings()['enabled'], 403);
        foreach ($this->rules($ticket) as $rule) {
            if ($rule['team_id'] === ($data['team_id'] ?? null) && ($rule['assignee_id'] ?? null) === ($data['assignee_id'] ?? null)) {
                return;
            }
        }abort(403);
    }

    public function prepare(string $id, string $flow): array
    {
        $event = $this->event($id, $flow);
        if ($flow === 'routing') {
            $t = Ticket::findOrFail($event->resource_id);

            return ['event_id' => $id, 'ticket' => ['id' => $t->id, 'type' => $t->type, 'category_id' => $t->category_id, 'priority' => $t->priority, 'version' => $t->version], 'rules' => $this->rules($t)];
        }
        $destinations = [];
        foreach (Outbox::settings()['destinations'] as $d) {
            if ($this->allowed($event, $d)) {
                $destinations[] = ['event_id' => $id, 'workflow' => $flow, 'destination_id' => $d['id']];
            }
        }

        return ['jobs' => $destinations];
    }

    private function allowed(object $event, array $d): bool
    {
        if (! $d['enabled'] || ! $d['approved'] || ! in_array($event->workflow, $d['workflows'], true)) {
            return false;
        }
        if ($event->workflow === 'daily') {
            return true;
        }
        $t = Ticket::find($event->resource_id);
        if (! $t || ! in_array($t->type, $d['types'], true) || ($d['team_ids'] && ! in_array($t->team_id, $d['team_ids'], true))) {
            return false;
        }

        return $event->workflow !== 'critical' || $t->priority === 'critical';
    }

    public function route(string $id, ?string $ruleId, int $version): array
    {
        return DB::transaction(function () use ($id, $ruleId, $version) {
            $event = $this->event($id, 'routing');
            DB::table('automation_events')->where('id', $id)->lockForUpdate()->first();
            $key = hash('sha256', 'route:'.$id);
            if (DB::table('automation_actions')->where('dedup', $key)->exists()) {
                return ['result' => 'duplicate_event'];
            }
            $ticket = Ticket::whereKey($event->resource_id)->lockForUpdate()->firstOrFail();
            $rules = $this->rules($ticket);
            $rule = collect($rules)->firstWhere('id', $ruleId);
            $result = 'skipped';
            if ($rule) {
                abort_unless($ticket->version === $version, 409);
            }
            if ($rule) {
                $actor = User::where('role_id', DB::table('roles')->where('code', 'automation')->value('id'))->where('active', true)->firstOrFail();
                app(TicketService::class)->assign($actor, $ticket->id, ['version' => $version, 'team_id' => $rule['team_id'], 'assignee_id' => $rule['assignee_id'] ?? null]);
                $result = 'succeeded';
            }
            DB::table('automation_actions')->insert(['id' => (string) Str::uuid(), 'dedup' => $key, 'event_id' => $id, 'status' => $result === 'skipped' ? ($ticket->team_id || $ticket->assignee_id || DB::table('ticket_activity')->where('ticket_id', $ticket->id)->where('action', 'assigned')->exists() ? 'skipped_manual_assignment' : 'skipped_no_eligible_rule') : $result, 'created_at' => now(), 'updated_at' => now()]);

            return ['result' => $result];
        }, 3);
    }

    public function claim(string $id, string $flow, string $destination): array
    {
        return DB::transaction(function () use ($id, $flow, $destination) {
            $event = $this->event($id, $flow);
            abort_if($flow === 'routing', 422);
            $d = collect(Outbox::settings()['destinations'])->firstWhere('id', $destination);
            abort_unless($d && $this->allowed($event, $d), 403);
            $key = hash('sha256', $id.':'.$destination);
            $job = (string) Str::uuid();
            if (! DB::table('automation_actions')->insertOrIgnore(['id' => $job, 'dedup' => $key, 'event_id' => $id, 'destination_id' => $destination, 'status' => 'dispatching', 'created_at' => now(), 'updated_at' => now()])) {
                return ['send' => false, 'result' => 'duplicate_event'];
            }

            return ['send' => true, 'job_id' => $job, 'event_id' => $id, 'workflow' => $flow, 'chat_id' => $d['chat_id'], 'text' => $this->message($event, $d)];
        }, 3);
    }

    private function message(object $event, array $destination): string
    {
        if ($event->workflow === 'daily') {
            $date = json_decode($event->payload, true)['date'];
            $from = Time::parse($date, 'Asia/Manila')->utc();
            $until = $from->addDay();
            $q = Ticket::whereIn('type', $destination['types']);
            if ($destination['team_ids']) {
                $q->whereIn('team_id', $destination['team_ids']);
            }$open = (clone $q)->whereIn('status', ['open', 'in_progress', 'pending']);
            $resolved = DB::table('sla_cycles')->whereIn('ticket_id', (clone $q)->select('id'))->where('resolved_at', '>=', $from)->where('resolved_at', '<', $until)->distinct()->count('ticket_id');
            $breaches = DB::table('sla_applications as a')->join('ticket_sla as s', fn ($j) => $j->on('a.ticket_id', '=', 's.ticket_id')->on('a.cycle', '=', 's.cycle'))->whereIn('a.ticket_id', (clone $open)->select('id'))->where(fn ($b) => $b->whereNotNull('a.response_breached_at')->orWhereNotNull('a.resolution_breached_at'))->count();

            return "TicketFlow daily summary — $date (Asia/Manila)\nCreated: ".(clone $q)->where('created_at', '>=', $from)->where('created_at', '<', $until)->count()."\nDistinct resolved tickets: $resolved\nCurrent open backlog: ".(clone $open)->count()."\nPending: ".(clone $open)->where('status', 'pending')->count()."\nCritical unresolved: ".(clone $open)->where('priority', 'critical')->count()."\nUnassigned (no agent): ".(clone $open)->whereNull('assignee_id')->count()."\nCurrent open tickets with recorded SLA breaches: $breaches\nBacklog and breach counts are current, not historical snapshots.";
        }
        $p = json_decode($event->payload, true);
        $text = "TicketFlow {$event->type}\n{$p['reference']} · {$p['type']} · {$p['priority']} · {$p['status']}\nCreated: {$p['created_at']}";
        foreach (['obligation', 'deadline', 'remaining_business_seconds', 'overdue_business_seconds', 'escalation_level'] as $k) {
            if (isset($p[$k])) {
                $text .= "\n$k: ".$p[$k];
            }
        }

        return $text."\n".rtrim(Outbox::settings()['web_url'], '/').'/tickets/'.$event->resource_id;
    }

    public function complete(string $job, string $result): array
    {
        return DB::transaction(function () use ($job, $result) {
            $row = DB::table('automation_actions')->where('id', $job)->lockForUpdate()->firstOrFail();
            if ($row->status !== 'dispatching') {
                return ['result' => 'duplicate_event'];
            }DB::table('automation_actions')->where('id', $job)->update(['status' => $result, 'updated_at' => now()]);

            return ['result' => $result];
        });
    }

    public function daily(): array
    {
        $s = Outbox::settings();
        abort_unless($s['enabled'] && $s['workflows']['daily'], 403);
        $now = Time::now('Asia/Manila');
        if ($now->format('H:i') < $s['daily_time']) {
            return ['jobs' => []];
        }$date = $now->subDay()->toDateString();
        $id = Outbox::insert('daily', 'report.daily', $date, 'daily:'.$date, ['date' => $date]);

        return $this->prepare($id, 'daily');
    }

    public function log(array $d): void
    {
        DB::table('automation_executions')->insertOrIgnore(['id' => (string) Str::uuid(), 'event_id' => $d['event_id'] ?? null, 'workflow' => $d['workflow'], 'source_workflow' => $d['source_workflow'] ?? null, 'execution_id' => $d['execution_id'], 'status' => $d['status'], 'attempt' => isset($d['event_id']) ? max(1, (int) DB::table('automation_events')->where('id', $d['event_id'])->value('attempts')) : ($d['attempt'] ?? 1), 'created_at' => now()]);
    }
}
