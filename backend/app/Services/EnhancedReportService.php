<?php

namespace App\Services;

use App\Models\Ticket;
use App\Models\User;
use App\Policies\TicketPolicy;
use Carbon\CarbonImmutable as Time;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class EnhancedReportService
{
    public function __construct(private TicketPolicy $policy, private SlaEngine $sla) {}

    private function scoped(User $user, array $filter)
    {
        $q = $this->policy->scope(Ticket::query(), $user);
        foreach (['type', 'priority', 'category_id', 'status', 'team_id', 'assignee_id'] as $key) {
            if (isset($filter[$key])) {
                $q->where($key, $filter[$key]);
            }
        }

return $q;
    }

    private function bounded($rows, int $limit, string $subject)
    {
        if ($rows->count() > $limit) {
            throw ValidationException::withMessages(['filters' => "Narrow the filters: enhanced reports support at most $limit $subject per request."]);
        }

return $rows;
    }

    private function period(string $timestamp, string $interval): string
    {
        $date = Time::parse($timestamp, 'UTC')->setTimezone('Asia/Manila');

        return match ($interval) {
            'week' => $date->startOfWeek(1)->toDateString(),'month' => $date->startOfMonth()->toDateString(),default => $date->toDateString()
        };
    }

    public function load(User $user, array $filter): array
    {
        abort_unless(array_intersect($user->permissions(), ['tickets.view_all', 'tickets.view_authorized', 'tickets.view_own']), 403);
        abort_if(! $user->staff() && isset($filter['assignee_id']), 403);
        $from = Time::parse($filter['from'])->utc();
        $until = Time::parse($filter['until'])->utc();
        abort_unless($until->greaterThan($from) && $until->getTimestamp() - $from->getTimestamp() <= 366 * 86400, 422);

        return DB::transaction(function () use ($user, $filter, $from, $until) {
            $interval = $filter['interval'] ?? 'day';
            $all = $this->scoped($user, $filter);
            $tickets = $this->bounded((clone $all)->where('created_at', '>=', $from)->where('created_at', '<', $until)->orderBy('id')->limit(501)->get(), 500, 'tickets in the creation cohort');
            $ids = $tickets->pluck('id')->all();
            $cycles = $this->bounded(DB::table('sla_cycles')->whereIn('ticket_id', $ids)->limit(1001)->get(), 1000, 'SLA cycles');
            $apps = $this->bounded(DB::table('sla_applications')->whereIn('ticket_id', $ids)->limit(1001)->get(), 1000, 'applied SLA cycles');
            $current = DB::table('ticket_sla')->whereIn('ticket_id', $ids)->pluck('cycle', 'ticket_id');
            $metrics = [];
            foreach (['response', 'resolution'] as $metric) {
                $metrics[$metric] = ['required_cycles' => 0, 'completed' => 0, 'compliant_completed' => 0, 'breached_completed' => 0, 'ongoing' => 0, 'stopped_incomplete' => 0, 'breached_obligations' => 0, 'average_business_hours' => null, 'compliance_percent' => null, '_seconds' => 0];
            }
            $tracked = [];
            $currentTracked = [];
            $breachedTickets = [];
            $overdue = [];
            $agentMap = [];
            $ticketMap = $tickets->keyBy('id');
            $agent = function (?string $id) use (&$agentMap) {
                $key = $id ?? 'unassigned';
                if (! isset($agentMap[$key])) {
                    $agentMap[$key] = ['id' => $id, 'name' => $id ? DB::table('users')->where('id', $id)->value('name') ?? 'Unknown historical actor' : 'Unassigned', 'currently_assigned_tickets' => 0, 'current_unresolved_workload' => 0, 'assigned_tickets_with_sla_breaches' => 0, 'recorded_resolution_events' => 0, 'tickets_resolved_by_recorded_actor' => 0, 'average_business_resolution_hours_for_current_assignment' => null, 'resolution_samples_for_current_assignment' => 0, '_seconds' => 0, '_resolved' => []];
                }

return $key;
            };
            foreach ($tickets as $ticket) {
                $key = $agent($ticket->assignee_id);
                $agentMap[$key]['currently_assigned_tickets']++;
                if (in_array($ticket->status, ['open', 'in_progress', 'pending'])) {
                    $agentMap[$key]['current_unresolved_workload']++;
                }
            }
            foreach ($apps as $application) {
                $state = $this->sla->calculate($application);
                $tracked[$application->ticket_id] = true;
                $isCurrent = (int) $current[$application->ticket_id] === (int) $application->cycle;
                if ($isCurrent) {
                    $currentTracked[$application->ticket_id] = true;
                }
                foreach (['response', 'resolution'] as $metric) {
                    $value = $state[$metric];
                    if (! $value['required']) {
                        continue;
                    }$row = &$metrics[$metric];
                    $row['required_cycles']++;
                    if ($value['breached']) {
                        $row['breached_obligations']++;
                        $breachedTickets[$application->ticket_id] = true;
                    }
                    if ($value['completed']) {
                        $row['completed']++;
                        $row[$value['breached'] ? 'breached_completed' : 'compliant_completed']++;
                        $row['_seconds'] += $value['elapsed_business_seconds'];
                        if ($metric === 'resolution') {
                            $key = $agent($ticketMap[$application->ticket_id]->assignee_id);
                            $agentMap[$key]['_seconds'] += $value['elapsed_business_seconds'];
                            $agentMap[$key]['resolution_samples_for_current_assignment']++;
                        }
                    } else {
                        $row[$value['stopped'] ? 'stopped_incomplete' : 'ongoing']++;
                    }
                    if ($isCurrent && in_array($ticketMap[$application->ticket_id]->status, ['open', 'in_progress', 'pending']) && $value['overdue_business_seconds'] > 0) {
                        $overdue[$application->ticket_id] = true;
                    }
                    unset($row);
                }
            }
            foreach ($metrics as &$row) {
                if ($row['completed']) {
                    $row['compliance_percent'] = round($row['compliant_completed'] / $row['completed'] * 100, 2);
                    $row['average_business_hours'] = round($row['_seconds'] / $row['completed'] / 3600, 4);
                }unset($row['_seconds']);
            }unset($row);
            foreach (array_keys($breachedTickets) as $id) {
                $key = $agent($ticketMap[$id]->assignee_id);
                $agentMap[$key]['assigned_tickets_with_sla_breaches']++;
            }
            $resolved = $this->bounded(DB::table('sla_cycles as s')->whereIn('s.ticket_id', (clone $all)->select('tickets.id'))->where('s.resolved_at', '>=', $from)->where('s.resolved_at', '<', $until)->limit(1001)->get(['s.ticket_id', 's.resolved_at']), 1000, 'resolution cycles in the selected period');
            $resolvedPeriods = [];
            $uniqueResolved = [];
            foreach ($resolved as $cycle) {
                $key = $this->period($cycle->resolved_at, $interval);
                $resolvedPeriods[$key] ??= ['label' => $key, 'resolved_cycles' => 0, '_tickets' => []];
                $resolvedPeriods[$key]['resolved_cycles']++;
                $resolvedPeriods[$key]['_tickets'][$cycle->ticket_id] = true;
                $uniqueResolved[$cycle->ticket_id] = true;
            }
            ksort($resolvedPeriods);
            foreach ($resolvedPeriods as &$row) {
                $row['resolved_tickets'] = count($row['_tickets']);
                unset($row['_tickets']);
            }unset($row);
            if ($user->staff()) {
                $events = $this->bounded(DB::table('ticket_activity')->whereIn('ticket_id', (clone $all)->select('tickets.id'))->where('occurred_at', '>=', $from)->where('occurred_at', '<', $until)->where('new_values_json->status', 'resolved')->limit(1001)->get(['ticket_id', 'actor_id']), 1000, 'recorded resolution events');
                foreach ($events as $event) {
                    if (! $event->actor_id) {
                        continue;
                    }$key = $agent($event->actor_id);
                    $agentMap[$key]['recorded_resolution_events']++;
                    $agentMap[$key]['_resolved'][$event->ticket_id] = true;
                }
            }
            foreach ($agentMap as &$row) {
                $row['tickets_resolved_by_recorded_actor'] = count($row['_resolved']);
                if ($row['resolution_samples_for_current_assignment']) {
                    $row['average_business_resolution_hours_for_current_assignment'] = round($row['_seconds'] / $row['resolution_samples_for_current_assignment'] / 3600, 4);
                }unset($row['_seconds'],$row['_resolved']);
            }unset($row);
            abort_if(count($agentMap) > 200, 422, 'Narrow agent groups.');
            $distribution = function (string $field) use ($tickets) {
                return $tickets->groupBy($field)->map(fn ($rows, $key) => ['label' => (string) $key, 'count' => $rows->count()])->values()->all();
            };
            $categories = $tickets->groupBy('category_id')->map(fn ($rows, $key) => ['label' => DB::table('categories')->where('id', $key)->value('name') ?? 'Unknown category', 'count' => $rows->count()])->values();
            abort_if($categories->count() > 200, 422, 'Narrow category groups.');
            $created = $tickets->groupBy(fn ($ticket) => $this->period($ticket->created_at->toISOString(), $interval))->map(fn ($rows, $key) => ['label' => $key, 'count' => $rows->count()])->sortBy('label')->values()->all();
            $aging = ['0–2 days' => 0, '3–7 days' => 0, '8–30 days' => 0, '31+ days' => 0];
            $unresolved = 0;
            $untrackedOpen = 0;
            foreach ($tickets as $ticket) {
                if (in_array($ticket->status, ['open', 'in_progress', 'pending'])) {
                    $unresolved++;
                    if (! isset($currentTracked[$ticket->id])) {
                        $untrackedOpen++;
                    }$days = max(0, (int) floor((Time::now('UTC')->getTimestamp() - $ticket->created_at->getTimestamp()) / 86400));
                    $aging[$days <= 2 ? '0–2 days' : ($days <= 7 ? '3–7 days' : ($days <= 30 ? '8–30 days' : '31+ days'))]++;
                }
            }

            return ['definitions' => ['cohort' => 'Current-authorized tickets created in the selected range; current status/team/agent filters apply. Outcomes and backlog are evaluated as of now, not as a historical end-date snapshot.', 'periods' => 'Asia/Manila; weeks start Monday. Resolution trends/actor counts use resolution-event dates independently of creation dates.', 'compliance' => 'Completed required tracked obligations only. Ongoing, stopped-incomplete and untracked cycles are excluded. Averages are business-clock hours from the existing SLA engine.', 'attribution' => 'Ownership/workload/breach counts and ownership averages use the current assignee, not historical blame. Resolver counts use recorded resolution activity actors; historical per-resolver cycle averages are unavailable.', 'reopened' => 'Distinct creation-cohort tickets ever reopened as of now. Resolution cycles and period-distinct resolved tickets are reported separately; per-period totals are not additive unique-ticket totals.'],
                'cohort_tickets' => $tickets->count(), 'tickets_with_tracked_cycles' => count($tracked), 'tickets_without_tracked_cycles' => $tickets->count() - count($tracked), 'tracked_cycles' => $apps->count(), 'untracked_cycles' => $cycles->count() - $apps->count(), 'response' => $metrics['response'], 'resolution' => $metrics['resolution'], 'breached_tickets' => count($breachedTickets), 'overdue_open_tickets' => count($overdue), 'untracked_open_tickets' => $untrackedOpen, 'pending_tickets' => $tickets->where('status', 'pending')->count(), 'reopened_tickets' => $tickets->filter(fn ($ticket) => $ticket->reopened_at !== null)->count(), 'current_backlog' => $unresolved, 'aging' => collect($aging)->map(fn ($count, $label) => ['label' => $label, 'count' => $count])->values()->all(), 'created' => $created, 'resolved' => array_values($resolvedPeriods), 'resolved_tickets_in_period' => count($uniqueResolved), 'resolved_cycles_in_period' => $resolved->count(), 'status' => $distribution('status'), 'priority' => $distribution('priority'), 'types' => $distribution('type'), 'categories' => $categories->all(), 'agents' => $user->staff() ? array_values($agentMap) : [], 'backlog_history' => null, 'backlog_history_reason' => 'No authoritative historical backlog snapshots are stored; no series is inferred.', 'resolver_average_hours' => null, 'resolver_average_reason' => 'SLA cycles do not have an immutable resolver link. Current-assignment averages and recorded actor event counts are shown separately.'];
        });
    }

    public function csv(User $user, array $filter): string
    {
        $data = $this->load($user, $filter);
        $rows = [['Metric', 'Value']];
        $walk = function ($value, string $path) use (&$walk, &$rows) {
            if (is_array($value)) {
                foreach ($value as $key => $child) {
                    $walk($child, $path === '' ? (string) $key : $path.'.'.$key);
                }
            } else {
                $rows[] = [$path, $value === null ? 'Unavailable' : $value];
            }
        };
        $walk($data, '');
        $cell = function ($value) {
            $text = (string) $value;
            if (preg_match('/^\s*[=+@-]|^[\t\r]/',$text)) {
                $text = "'".$text;
            }

return '"'.str_replace('"','""',$text).'"';
        };

        return "\xef\xbb\xbf".implode("\r\n",array_map(fn ($row) => implode(',',array_map($cell,$row)),$rows))."\r\n";
    }
}
