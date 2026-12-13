<?php

namespace App\Services;

use App\Models\Ticket;
use App\Services\Automation\Outbox;
use Carbon\CarbonImmutable as Time;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class SlaEngine
{
    public function __construct(private BusinessCalendar $calendar, private NotificationService $notifications) {}

    public function start(Ticket $ticket): void
    {
        $foundation = DB::table('ticket_sla')->where('ticket_id', $ticket->id)->firstOrFail();
        if (DB::table('sla_applications')->where('ticket_id', $ticket->id)->where('cycle', $foundation->cycle)->exists()) {
            return;
        }
        $policy = DB::table('sla_policies')->where('active', true)->whereIn('ticket_type', [$ticket->type, 'both'])->whereIn('priority', [$ticket->priority, 'all'])->where(fn ($q) => $q->whereNull('team_id')->orWhere('team_id', $ticket->team_id))->orderByRaw('CASE WHEN team_id IS NULL THEN 0 ELSE 1 END DESC')->orderByRaw("CASE WHEN ticket_type='both' THEN 0 ELSE 1 END DESC")->orderByRaw("CASE WHEN priority='all' THEN 0 ELSE 1 END DESC")->orderBy('id')->first();
        if (! $policy) {
            return;
        }
        $snapshot = ['name' => $policy->name, 'revision' => $policy->revision, 'response_minutes' => $policy->response_minutes, 'resolution_minutes' => $policy->resolution_minutes, 'calendar' => json_decode($policy->calendar, true)];
        $start = Time::parse($foundation->cycle_started_at, 'UTC');
        $response = ! $foundation->first_response_at;
        DB::table('sla_applications')->insertOrIgnore(['id' => (string) Str::uuid(), 'ticket_id' => $ticket->id, 'policy_id' => $policy->id, 'cycle' => $foundation->cycle, 'snapshot' => json_encode($snapshot), 'started_at' => $start, 'response_required' => $response, 'response_due_at' => $response ? $this->calendar->deadline($start, $policy->response_minutes * 60, $snapshot['calendar']) : null, 'resolution_due_at' => $this->calendar->deadline($start, $policy->resolution_minutes * 60, $snapshot['calendar']), 'active' => true, 'next_check_at' => now()]);
    }

    public function calculate(object $application, ?Time $now = null): array
    {
        $now ??= Time::now('UTC');
        $snapshot = json_decode($application->snapshot, true);
        $start = Time::parse($application->started_at, 'UTC');
        $sla = DB::table('ticket_sla')->where('ticket_id', $application->ticket_id)->firstOrFail();
        $cycle = DB::table('sla_cycles')->where('ticket_id', $application->ticket_id)->where('cycle', $application->cycle)->firstOrFail();
        $pauses = DB::table('sla_pauses')->where('ticket_id', $application->ticket_id)->where('cycle', $application->cycle)->where('reason', 'awaiting_requester')->get();
        $metrics = [];
        foreach (['response', 'resolution'] as $metric) {
            $required = $metric !== 'response' || (bool) $application->response_required;
            $completedAt = $metric === 'response' ? $cycle->first_response_at : $cycle->resolved_at;
            $stop = $completedAt ?? $cycle->ended_at;
            $end = $stop ? min($now->getTimestamp(), Time::parse($stop, 'UTC')->getTimestamp()) : $now->getTimestamp();
            $excluded = [];
            $paused = false;
            foreach ($pauses as $pause) {
                $a = max($start->getTimestamp(), Time::parse($pause->started_at, 'UTC')->getTimestamp());
                $b = min($end, $pause->ended_at ? Time::parse($pause->ended_at, 'UTC')->getTimestamp() : $end);
                if ($b > $a) {
                    $excluded[] = [$a, $b];
                }if (! $pause->ended_at && ! $stop) {
                    $paused = true;
                }
            }
            $target = (int) $snapshot[$metric.'_minutes'] * 60;
            $due = $required ? $this->calendar->deadline($start, $target, $snapshot['calendar'], $excluded) : null;
            $elapsed = $required ? $this->calendar->seconds($start, Time::createFromTimestampUTC(max($start->getTimestamp(), $end)), $snapshot['calendar'], $excluded) : 0;
            $breach = $application->{$metric.'_breached_at'} ?? null;
            $metrics[$metric] = ['required' => $required, 'due_at' => $due?->toISOString(), 'completed_at' => $completedAt ? Time::parse($completedAt, 'UTC')->toISOString() : null, 'completed' => (bool) $completedAt, 'stopped' => (bool) $cycle->ended_at, 'paused' => $paused && $required, 'target_minutes' => $snapshot[$metric.'_minutes'], 'elapsed_business_seconds' => $elapsed, 'remaining_business_seconds' => max(0, $target - $elapsed), 'overdue_business_seconds' => max(0, $elapsed - $target), 'breached' => $required && ($breach !== null || $elapsed > $target), 'breached_at' => $breach ? Time::parse($breach, 'UTC')->toISOString() : ($required && $elapsed > $target ? $due->toISOString() : null)];
        }

        return ['tracked' => true, 'application_id' => $application->id, 'cycle' => $application->cycle, 'policy_name' => $snapshot['name'], 'policy_revision' => $snapshot['revision'], 'timezone' => $snapshot['calendar']['timezone'], 'response' => $metrics['response'], 'resolution' => $metrics['resolution']];
    }

    public function sync(Ticket $ticket, bool $escalate = true): void
    {
        $cycle = DB::table('ticket_sla')->where('ticket_id', $ticket->id)->value('cycle');
        $application = DB::table('sla_applications')->where('ticket_id', $ticket->id)->where('cycle', $cycle)->lockForUpdate()->first();
        if (! $application) {
            return;
        }
        $data = $this->calculate($application);
        $active = in_array($ticket->status, ['open', 'in_progress', 'pending'], true);
        $changed = false;
        $values = ['active' => $active, 'next_check_at' => now()->addMinute()];
        foreach (['response', 'resolution'] as $metric) {
            $state = $data[$metric];
            $values[$metric.'_due_at'] = $state['due_at'] ? Time::parse($state['due_at']) : null;
            if (! $application->{$metric.'_breached_at'} && $state['breached']) {
                $values[$metric.'_breached_at'] = Time::parse($state['breached_at']);
                Outbox::record('sla.breached', $ticket, $application->id.':'.$metric.':breached', ['obligation' => $metric, 'deadline' => $state['due_at'], 'remaining_business_seconds' => $state['remaining_business_seconds'], 'overdue_business_seconds' => $state['overdue_business_seconds']]);
                $changed = true;
            }
        }
        DB::table('sla_applications')->where('id', $application->id)->update($values);
        if ($escalate) {
            $policy = DB::table('sla_policies')->where('id', $application->policy_id)->where('active', true)->first();
            if ($policy) {
                foreach (json_decode($policy->rules, true) as $rule) {
                    if (! $rule['enabled']) {
                        continue;
                    }[$metric,$kind] = explode('_', $rule['kind']);
                    $state = $data[$metric];
                    if (! $state['required'] || (! $active && ! $state['completed'])) {
                        continue;
                    }
                    $matches = $kind === 'approaching' ? ! $state['completed'] && ! $state['paused'] && ! $state['breached'] && $state['remaining_business_seconds'] <= $rule['minutes'] * 60 : $state['breached'] && $state['overdue_business_seconds'] >= $rule['minutes'] * 60;
                    if (! $matches) {
                        continue;
                    }$key = $rule['kind'];
                    $id = (string) Str::uuid();
                    $inserted = DB::table('sla_escalations')->insertOrIgnore(['id' => $id, 'application_id' => $application->id, 'rule_key' => $key, 'rule_snapshot' => json_encode($rule), 'occurred_at' => now()]);
                    if ($inserted) {
                        $extra = ['obligation' => $metric, 'deadline' => $state['due_at'], 'remaining_business_seconds' => $state['remaining_business_seconds'], 'overdue_business_seconds' => $state['overdue_business_seconds'], 'escalation_level' => $key];
                        Outbox::record($kind === 'approaching' ? 'sla.approaching' : 'sla.escalated', $ticket, $application->id.':'.$key, $extra);
                        $this->notifications->notify($ticket, 'sla_'.$key, 'SLA escalation: '.$metric.' '.($kind === 'approaching' ? 'deadline approaching' : 'deadline breached'), 'sla:'.$application->id.':'.$key, true);
                        $changed = true;
                    }
                }
            }
        }
        if ($changed) {
            Realtime::ticket($ticket->id);
        }
    }

    public function current(Ticket $ticket): array
    {
        $cycle = DB::table('ticket_sla')->where('ticket_id', $ticket->id)->value('cycle');
        $application = DB::table('sla_applications')->where('ticket_id', $ticket->id)->where('cycle', $cycle)->first();

        return $application ? $this->calculate($application) : ['tracked' => false, 'cycle' => $cycle, 'reason' => 'No policy was applied to this cycle. Legacy cycles are not assigned retrospective commitments.'];
    }
}
