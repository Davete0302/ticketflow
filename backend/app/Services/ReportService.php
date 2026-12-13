<?php

namespace App\Services;

use App\Models\Ticket;
use App\Models\User;
use App\Policies\TicketPolicy;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;

class ReportService
{
    public function __construct(private TicketPolicy $policy) {}

    private function query(User $user, array $filter, bool $dates = true)
    {
        $q = DB::table('tickets as t')->whereIn('t.id', $this->policy->scope(Ticket::query(), $user)->select('tickets.id'));
        if ($dates && isset($filter['from'])) {
            $q->where('t.created_at', '>=', Carbon::parse($filter['from'])->utc())->where('t.created_at', '<', Carbon::parse($filter['until'])->utc());
        }foreach (['type', 'category_id', 'status', 'priority', 'assignee_id'] as $field) {
            if (isset($filter[$field])) {
                $q->where('t.'.$field, $filter[$field]);
            }
        }

return $q;
    }

    public function load(User $user, array $filter, bool $dashboard = false): array
    {
        abort_unless(array_intersect($user->permissions(), ['tickets.view_all', 'tickets.view_authorized', 'tickets.view_own']), 403);
        if (! $dashboard) {
            abort_unless(isset($filter['from'],$filter['until']), 422);
            $from = Carbon::parse($filter['from'])->utc();
            $until = Carbon::parse($filter['until'])->utc();
            abort_unless($until->greaterThan($from) && $until->diffInSeconds($from, true) <= 366 * 86400, 422, 'Choose at most 366 days.');
        }
        abort_if(! $user->staff() && isset($filter['assignee_id']), 403);

        return DB::transaction(function () use ($user, $filter, $dashboard) {
            $q = $this->query($user, $filter);
            $total = (clone $q)->count();
            $group = function ($query, string $label, string $key, int $limit = 200, bool $top = false) {
                $rows = $query->selectRaw("$label as label, COUNT(*) as count")->groupByRaw($key)->orderByDesc('count')->orderBy('label')->limit($limit + 1)->get();
                abort_if(! $top && $rows->count() > $limit, 422, 'Narrow report filters.');

                return $rows->map(fn ($r) => ['label' => $r->label ?? 'Unassigned', 'count' => (int) $r->count])->all();
            };
            $status = $group(clone $q, 't.status', 't.status');
            $priority = $group(clone $q, 't.priority', 't.priority');
            $categories = $group((clone $q)->join('categories as c', 'c.id', '=', 't.category_id'), "CONCAT(c.name,' (',c.ticket_type,')')", 'c.id,c.name,c.ticket_type', $dashboard ? 10 : 200, $dashboard);
            if ($dashboard && count($categories) > 10) {
                $categories = array_slice($categories, 0, 10);
                $categories[] = ['label' => 'Other categories', 'count' => $total - array_sum(array_column($categories, 'count'))];
            }
            $created = $dashboard ? [] : $group(clone $q, 'DATE(DATE_ADD(t.created_at, INTERVAL 8 HOUR))', 'DATE(DATE_ADD(t.created_at, INTERVAL 8 HOUR))', 366);
            usort($created, fn ($a, $b) => strcmp($a['label'], $b['label']));
            $workload = $dashboard ? [] : $group((clone $q)->leftJoin('users as a', 'a.id', '=', 't.assignee_id')->whereIn('t.status', ['open', 'in_progress', 'pending']), "COALESCE(a.name,'Unassigned')", 't.assignee_id,a.name');
            $resolved = [];
            $average = null;
            $samples = 0;
            if (! $dashboard) {
                $cycles = $this->query($user, $filter, false)->join('sla_cycles as s', 's.ticket_id', '=', 't.id')->whereNotNull('s.resolved_at')->where('s.resolved_at', '>=', Carbon::parse($filter['from'])->utc())->where('s.resolved_at', '<', Carbon::parse($filter['until'])->utc());
                $rows = (clone $cycles)->selectRaw('DATE(DATE_ADD(s.resolved_at, INTERVAL 8 HOUR)) as label,COUNT(DISTINCT t.id) as count')->groupByRaw('DATE(DATE_ADD(s.resolved_at, INTERVAL 8 HOUR))')->orderBy('label')->limit(367)->get();
                $resolved = $rows->map(fn ($r) => ['label' => $r->label, 'count' => (int) $r->count])->all();
                $stats = (clone $cycles)->whereColumn('s.resolved_at', '>=', 's.started_at')->selectRaw('AVG(TIMESTAMPDIFF(MICROSECOND,s.started_at,s.resolved_at)/3600000000.0) as hours,COUNT(*) as samples')->first();
                $average = $stats->hours === null ? null : (float) $stats->hours;
                $samples = (int) $stats->samples;
            }
            $recent = [];
            if ($dashboard) {
                $staff = $this->policy->scope(Ticket::query(), $user, true)->select('tickets.id');
                $rows = (clone $q)->join('ticket_activity as x', 'x.ticket_id', '=', 't.id')->leftJoin('users as u', 'u.id', '=', 'x.actor_id')->where(fn ($q) => $q->where('x.visibility', 'public')->orWhereIn('t.id', $staff))->orderByDesc('x.occurred_at')->orderByDesc('x.id')->limit(20)->get(['x.ticket_id', 'x.description', 'x.occurred_at', 'u.name as actor_name']);
                $recent = TicketService::rows($rows);
            }

            return ['total' => $total, 'unassigned' => (clone $q)->whereNull('t.assignee_id')->count(), 'status' => $status, 'priority' => $priority, 'categories' => $categories, 'created' => $created, 'resolved' => $resolved, 'workload' => $workload, 'average_hours' => $average, 'resolution_samples' => $samples, 'recent' => $recent];
        });
    }

    public function csv(User $user, array $filter): string
    {
        $data = $this->load($user, $filter);
        $rows = [['TicketFlow aggregate report', 'Asia/Manila dates; resolution cycle hours include Pending'], ['Total tickets', $data['total']], ['Unassigned', $data['unassigned']], ['Average resolution hours', $data['average_hours']], ['Valid resolution cycles', $data['resolution_samples']], ['Section', 'Group', 'Count']];
        foreach (['status', 'priority', 'categories', 'created', 'resolved', 'workload'] as $section) {
            foreach ($data[$section] as $row) {
                $rows[] = [$section, $row['label'], $row['count']];
            }
        }$cell = function ($v) {
            $s = (string) ($v ?? '');
            if (preg_match('/^\s*[=+@-]|^[\t\r]/',$s)) {
                $s = "'".$s;
            }

return '"'.str_replace('"','""',$s).'"';
        };

        return "\xef\xbb\xbf".implode("\r\n",array_map(fn ($row) => implode(',',array_map($cell,$row)),$rows))."\r\n";
    }
}
