<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\Access;
use App\Services\BusinessCalendar;
use App\Services\SlaEngine;
use App\Services\TicketService;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class SlaController extends Controller
{
    public function index(Request $r)
    {
        Access::require($r->user(), 'settings.manage', true);

        return ['policies' => DB::table('sla_policies')->orderBy('name')->limit(501)->get()->map(fn ($p) => [...(array) $p, 'calendar' => json_decode($p->calendar, true), 'rules' => json_decode($p->rules, true)]), 'teams' => DB::table('teams')->where('active', true)->orderBy('name')->limit(200)->get(['id', 'name'])];
    }

    public function save(Request $r, ?string $id = null)
    {
        $d = $r->validate(['name' => 'required|string|min:1|max:100', 'ticket_type' => 'required|in:internal_it,customer_support,both', 'priority' => 'required|in:low,medium,high,critical,all', 'team_id' => 'nullable|uuid', 'active' => 'required|boolean', 'response_minutes' => 'required|integer|min:1|max:525600', 'resolution_minutes' => 'required|integer|min:1|max:525600', 'calendar' => 'required|array:timezone,weekdays,start,end,always_open', 'calendar.timezone' => 'required|timezone', 'calendar.weekdays' => 'required|array|min:1|max:7', 'calendar.weekdays.*' => 'required|integer|between:1,7|distinct', 'calendar.start' => 'required|date_format:H:i', 'calendar.end' => 'required|date_format:H:i|after:calendar.start', 'calendar.always_open' => 'required|boolean', 'rules' => 'present|array|max:4', 'rules.*' => 'array:kind,minutes,enabled', 'rules.*.kind' => 'required|in:response_approaching,resolution_approaching,response_breached,resolution_breached|distinct', 'rules.*.minutes' => 'required|integer|min:0|max:43200', 'rules.*.enabled' => 'required|boolean']);
        $d['calendar']['weekdays'] = array_map('intval', $d['calendar']['weekdays']);

        return DB::transaction(function () use ($r, $d, $id) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'settings.manage', true);
            if (! empty($d['team_id'])) {
                abort_unless(DB::table('teams')->where('id', $d['team_id'])->where('active', true)->exists(), 422);
            }
            $key = ($d['team_id'] ?? 'global').':'.$d['ticket_type'].':'.$d['priority'];
            abort_if(DB::table('sla_policies')->where('scope_key', $key)->when($id, fn ($q) => $q->where('id', '!=', $id))->exists(), 422, 'A policy already exists for that scope.');
            try {
                app(BusinessCalendar::class)->deadline(CarbonImmutable::now('UTC'), max($d['response_minutes'], $d['resolution_minutes']) * 60, $d['calendar']);
            } catch (\DomainException) {
                throw ValidationException::withMessages(['calendar' => 'The target must fit within ten years of the selected business calendar.']);
            }
            $old = $id ? DB::table('sla_policies')->where('id', $id)->lockForUpdate()->firstOrFail() : null;
            $values = ['name' => trim($d['name']), 'ticket_type' => $d['ticket_type'], 'priority' => $d['priority'], 'team_id' => $d['team_id'] ?? null, 'scope_key' => $key, 'active' => $d['active'], 'revision' => ($old->revision ?? 0) + 1, 'response_minutes' => $d['response_minutes'], 'resolution_minutes' => $d['resolution_minutes'], 'calendar' => json_encode($d['calendar']), 'rules' => json_encode($d['rules']), 'updated_at' => now()];
            $id ??= (string) Str::uuid();
            if ($old) {
                DB::table('sla_policies')->where('id', $id)->update($values);
            } else {
                DB::table('sla_policies')->insert(['id' => $id, ...$values, 'created_at' => now()]);
            }Access::audit($actor, 'sla_policy_updated', $actor->id, ['policy_id' => $id, 'revision' => $values['revision']]);

            return ['id' => $id];
        });
    }

    public function ticket(Request $r, string $id)
    {
        $ticket = app(TicketService::class)->visible($r->user(), $id);
        $engine = app(SlaEngine::class);

        return ['current' => $engine->current($ticket), 'history' => DB::table('sla_applications')->where('ticket_id', $id)->orderByDesc('cycle')->limit(50)->get()->map(fn ($row) => $engine->calculate($row))];
    }
}
