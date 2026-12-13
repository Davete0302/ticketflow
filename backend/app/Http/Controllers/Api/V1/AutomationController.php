<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\Access;
use App\Services\Automation\Integration;
use App\Services\Automation\Outbox;
use App\Services\Automation\Signature;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class AutomationController extends Controller
{
    public function __construct(private Integration $integration) {}

    private function admin(Request $r): void
    {
        Access::require($r->user(), 'settings.manage', true);
    }

    public function index(Request $r)
    {
        $this->admin($r);
        $page = $r->validate(['page' => 'nullable|integer|min:0|max:100000'])['page'] ?? 0;

        return ['catalog' => \App\Services\Automation\Catalog::items(), 'settings' => Outbox::settings(), 'health' => ['signing_configured' => (bool) Signature::ready(), 'n8n_url_configured' => (bool) filter_var(config('automation.n8n_url'), FILTER_VALIDATE_URL), 'live_connection' => 'unverified', 'last_delivery' => DB::table('automation_events')->where('status', 'delivered')->orderByDesc('updated_at')->value('updated_at')], 'counts' => DB::table('automation_events')->selectRaw('status, COUNT(*) as total')->groupBy('status')->pluck('total', 'status'), 'events' => DB::table('automation_events')->orderByDesc('created_at')->offset($page * 25)->limit(25)->get(['id', 'workflow', 'type', 'status', 'attempts', 'next_retry_at', 'last_result', 'created_at']), 'executions' => DB::table('automation_executions')->orderByDesc('created_at')->offset($page * 25)->limit(25)->get(), 'actions' => DB::table('automation_actions')->orderByDesc('created_at')->offset($page * 25)->limit(25)->get(['id', 'event_id', 'status', 'created_at']), 'total' => DB::table('automation_events')->count()];
    }


    public function options(Request $r)
    {
        $this->admin($r);
        $categories = DB::table('categories')->where('active', true)->orderBy('name')->limit(501)->get(['id','name','ticket_type']);
        $teams = DB::table('teams')->where('active', true)->orderBy('name')->limit(201)->get(['id','name']);
        $staff = DB::table('users')->join('roles','roles.id','=','users.role_id')->where('users.active',true)->where('users.must_change_password',false)->where('roles.code','support_agent')->orderBy('users.name')->limit(1001)->get(['users.id','users.name']);
        abort_if($categories->count()>500 || $teams->count()>200 || $staff->count()>1000,422,'Too many configuration records. Narrow the active configuration.');
        $members = DB::table('team_members')->whereIn('team_id',$teams->pluck('id'))->get()->groupBy('team_id');
        foreach ($teams as $team) $team->members = ($members[$team->id] ?? collect())->pluck('user_id')->values();
        return compact('categories','teams','staff');
    }
    public function checkConnection(Request $r)
    {
        $this->admin($r);
        $url = rtrim(config('automation.n8n_url'),'/');
        abort_unless(filter_var($url,FILTER_VALIDATE_URL) && in_array(parse_url($url,PHP_URL_SCHEME),['http','https']),422,'Configure a valid n8n URL in the server environment.');
        try {
            $response = \Illuminate\Support\Facades\Http::connectTimeout(3)->timeout(5)->withoutRedirecting()->get($url.'/healthz');
            $reachable = $response->successful() && $response->json('status') === 'ok';
            return ['reachable'=>$reachable,'checked_at'=>now()->toISOString(),'message'=>$reachable ? 'n8n health endpoint responded. Signing, activation and message delivery still need separate verification.' : 'n8n did not return a healthy endpoint response. Check the configured URL and dedicated container.'];
        } catch (\Throwable) {
            return ['reachable'=>false,'checked_at'=>now()->toISOString(),'message'=>'n8n health check failed. Check Docker, the configured server URL and network access. No workflow was enabled or message sent.'];
        }
    }

    public function save(Request $r)
    {
        $this->admin($r);
        $d = $r->validate([
            'version' => 'required|integer|min:1', 'enabled' => 'required|boolean', 'ready' => 'required|boolean', 'workflows' => 'required|array:routing,critical,sla,daily', 'workflows.routing' => 'required|boolean', 'workflows.critical' => 'required|boolean', 'workflows.sla' => 'required|boolean', 'workflows.daily' => 'required|boolean', 'daily_time' => 'required|date_format:H:i', 'web_url' => 'required|url:http,https|max:300',
            'rules' => 'present|array|max:50', 'rules.*' => 'array:id,enabled,order,type,category_id,priority,team_id,assignee_id', 'rules.*.id' => 'required|string|regex:/^[a-zA-Z0-9_-]{1,40}$/|distinct', 'rules.*.enabled' => 'required|boolean', 'rules.*.order' => 'required|integer|min:0|max:1000', 'rules.*.type' => 'nullable|in:internal_it,customer_support', 'rules.*.category_id' => 'nullable|uuid|exists:categories,id', 'rules.*.priority' => 'nullable|in:low,medium,high,critical', 'rules.*.team_id' => ['required', 'uuid', Rule::exists('teams', 'id')->where('active', true)], 'rules.*.assignee_id' => 'nullable|uuid|exists:users,id',
            'destinations' => 'present|array|max:20', 'destinations.*' => 'array:id,enabled,approved,chat_id,types,team_ids,workflows', 'destinations.*.id' => 'required|string|regex:/^[a-zA-Z0-9_-]{1,40}$/|distinct', 'destinations.*.enabled' => 'required|boolean', 'destinations.*.approved' => 'required|boolean', 'destinations.*.chat_id' => 'required|string|regex:/^-?[0-9]{1,24}$/', 'destinations.*.types' => 'required|array|min:1|max:2', 'destinations.*.types.*' => 'in:internal_it,customer_support', 'destinations.*.team_ids' => 'present|array|max:50', 'destinations.*.team_ids.*' => 'uuid|exists:teams,id', 'destinations.*.workflows' => 'required|array|min:1|max:3', 'destinations.*.workflows.*' => 'in:critical,sla,daily',
        ]);

        return DB::transaction(function () use ($r, $d) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'settings.manage', true);
            $row = DB::table('automation_settings')->where('id', 1)->lockForUpdate()->firstOrFail();
            abort_unless((int) $row->version === $d['version'], 409);
            if ($d['enabled']) {
                abort_unless(Signature::ready() && $d['ready'], 422, 'Configure keys and confirm workflow readiness first.');
                foreach (['critical', 'sla', 'daily'] as $flow) {
                    if ($d['workflows'][$flow]) {
                        abort_unless(collect($d['destinations'])->contains(fn ($v) => $v['enabled'] && $v['approved'] && in_array($flow, $v['workflows'])), 422, 'Configure an approved destination.');
                    }
                }
            }foreach ($d['rules'] as $rule) {
                if (!empty($rule['category_id'])) {
                    $category = DB::table('categories')->where('id',$rule['category_id'])->where('active',true)->first();
                    abort_unless($category && (empty($rule['type']) || $category->ticket_type === 'both' || $category->ticket_type === $rule['type']),422,'A routing category is inactive or incompatible with the selected ticket type.');
                }
                if (! empty($rule['assignee_id'])) {
                    $u = User::find($rule['assignee_id']);
                    abort_unless($u && $u->active && ! $u->must_change_password && $u->roleCode() === 'support_agent' && DB::table('team_members')->where('team_id', $rule['team_id'])->where('user_id', $u->id)->exists(), 422);
                }
            }$enabled = $d['enabled'];
            unset($d['version'],$d['enabled']);
            DB::table('automation_settings')->where('id', 1)->update(['enabled' => $enabled, 'configuration' => json_encode($d), 'version' => $row->version + 1, 'updated_at' => now()]);
            Access::audit($actor, 'automation_settings_updated', $actor->id, ['enabled' => $enabled]);

            return ['saved' => true];
        });
    }

    public function retry(Request $r, string $id)
    {
        $this->admin($r);

        return DB::transaction(function () use ($r, $id) {
            $actor = Access::actor($r->user());
            Access::require($actor, 'settings.manage', true);
            $row = DB::table('automation_events')->where('id', $id)->lockForUpdate()->firstOrFail();
            abort_unless($row->status === 'failed' && in_array($row->last_result, ['temporary_network_failure', 'attempt_limit']) && $row->attempts < 10, 422);
            DB::table('automation_events')->where('id', $id)->update(['status' => 'pending', 'attempt_limit' => min(10, $row->attempts + 5), 'next_retry_at' => now(), 'last_result' => 'authorized_retry', 'updated_at' => now()]);
            Access::audit($actor, 'automation_event_retried', $actor->id, ['event_id' => $id]);

            return ['queued' => true];
        });
    }

    public function prepare(Request $r)
    {
        $d = $r->validate(['event_id' => 'required|uuid', 'workflow' => 'required|in:routing,critical,sla', 'webhook_nonce' => 'required|string|regex:/^[a-zA-Z0-9-]{16,64}$/', 'webhook_key' => 'required|string|max:40', 'webhook_timestamp' => 'required|integer']);
        abort_unless(abs(now()->timestamp - $d['webhook_timestamp']) <= 300, 401);
        abort_unless(DB::table('automation_nonces')->insertOrIgnore(['id' => hash('sha256', 'webhook:'.$d['webhook_key'].':'.$d['webhook_nonce']), 'expires_at' => now()->addMinutes(11)]), 409);

        return $this->integration->prepare($d['event_id'], $d['workflow']);
    }

    public function route(Request $r)
    {
        $d = $r->validate(['event_id' => 'required|uuid', 'rule_id' => 'nullable|string|max:40', 'version' => 'required|integer|min:1']);

        return $this->integration->route($d['event_id'], $d['rule_id'] ?? null, $d['version']);
    }

    public function claim(Request $r)
    {
        $d = $r->validate(['event_id' => 'required|uuid', 'workflow' => 'required|in:critical,sla,daily', 'destination_id' => 'required|string|max:40']);

        return $this->integration->claim($d['event_id'], $d['workflow'], $d['destination_id']);
    }

    public function complete(Request $r)
    {
        $d = $r->validate(['job_id' => 'required|uuid', 'result' => ['required', Rule::in(['succeeded', 'ambiguous', 'external_service_failure'])]]);

        return $this->integration->complete($d['job_id'], $d['result']);
    }

    public function daily()
    {
        return $this->integration->daily();
    }

    public function log(Request $r)
    {
        $d = $r->validate(['event_id' => 'nullable|uuid|exists:automation_events,id', 'workflow' => 'required|in:routing,critical,sla,daily,error', 'source_workflow' => 'nullable|string|regex:/^[a-zA-Z0-9_-]{1,80}$/', 'execution_id' => 'required|string|regex:/^[a-zA-Z0-9_-]{1,80}$/', 'status' => ['required', Rule::in(Integration::RESULTS)], 'attempt' => 'nullable|integer|min:1|max:100']);
        $this->integration->log($d);

        return ['recorded' => true];
    }
}
