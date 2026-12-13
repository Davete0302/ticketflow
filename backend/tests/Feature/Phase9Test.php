<?php

namespace Tests\Feature;

use App\Models\Ticket;
use App\Models\User;
use App\Services\Automation\Integration;
use App\Services\Automation\Outbox;
use App\Services\Automation\Signature;
use App\Services\TicketService;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Phase9Test extends TestCase
{
    use DatabaseMigrations;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed();
        config(['ticketflow.realtime_enabled' => false, 'automation.secret' => str_repeat('test-key-', 8), 'automation.key_id' => 'test-v1', 'automation.n8n_url' => 'http://127.0.0.1:5689']);
        $this->travelTo(CarbonImmutable::parse('2026-12-11T01:00:00Z'));
    }

    protected function tearDown(): void
    {
        $this->travelBack();
        parent::tearDown();
    }

    private function user(string $role): User
    {
        return User::create(['name' => $role, 'username' => $role, 'password_hash' => Hash::make('Only a fixture passphrase!'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    private function settings(array $extra = []): array
    {
        $s = Outbox::settings();
        $s = [...$s, 'enabled' => true, 'ready' => true, 'workflows' => ['routing' => true, 'critical' => true, 'sla' => true, 'daily' => true], ...$extra];
        $enabled = $s['enabled'];
        unset($s['enabled'],$s['version']);
        DB::table('automation_settings')->where('id', 1)->update(['enabled' => $enabled, 'configuration' => json_encode($s)]);

        return $s;
    }

    private function ticket(User $employee): Ticket
    {
        return app(TicketService::class)->create($employee, ['title' => 'Fixture', 'description' => 'Private customer details NEVER exported', 'type' => 'internal_it', 'category_id' => DB::table('categories')->where('ticket_type', 'internal_it')->value('id'), 'priority' => 'critical']);
    }

    private function signed(string $action, array $data, ?array $headers = null)
    {
        $path = '/api/v1/automation/integration/'.$action;
        $body = json_encode($data);
        $headers ??= Signature::headers('POST', $path, $body);

        return $this->call('POST', $path, [], [], [], ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json', ...collect($headers)->mapWithKeys(fn ($v, $k) => ['HTTP_'.str_replace('-', '_', strtoupper($k)) => $v])->all()], $body);
    }

    public function test_signed_requests_expiry_replay_rotation_and_admin_scope(): void
    {
        $this->settings();
        $data = ['workflow' => 'error', 'execution_id' => 'fixture', 'status' => 'invalid_event'];
        $path = '/api/v1/automation/integration/log';
        $headers = Signature::headers('POST', $path, json_encode($data));
        $this->postJson($path, $data)->assertUnauthorized();
        $this->signed('log', $data, $headers)->assertOk();
        $this->signed('log', $data, $headers)->assertConflict();
        $headers['X-TF-Time'] = (string) (now()->timestamp - 301);
        $this->signed('log', $data, $headers)->assertUnauthorized();
        config(['automation.previous_key_id' => 'old', 'automation.previous_secret' => str_repeat('previous-', 8)]);
        $body = json_encode($data);
        $ts = (string) now()->timestamp;
        $nonce = (string) Str::uuid();
        $this->signed('log', $data, ['X-TF-Key' => 'old', 'X-TF-Time' => $ts, 'X-TF-Nonce' => $nonce, 'X-TF-Signature' => Signature::digest('POST', $path, $ts, $nonce, $body, config('automation.previous_secret'))])->assertOk();
        Sanctum::actingAs($this->user('employee'));
        $this->getJson('/api/v1/automation')->assertForbidden();
        $this->assertDatabaseCount('automation_executions', 1);
    }

    public function test_transactional_outbox_redacts_and_retries_without_network_in_ticket_path(): void
    {
        Http::preventStrayRequests();
        $this->settings();
        $employee = $this->user('employee');
        DB::beginTransaction();
        $this->ticket($employee);
        $this->assertDatabaseCount('automation_events', 3);
        DB::rollBack();
        $this->assertDatabaseCount('automation_events', 0);
        $t = $this->ticket($employee);
        $routing = DB::table('automation_events')->where('workflow', 'routing')->first();
        $this->assertStringNotContainsString('Private', json_encode(DB::table('automation_events')->get()));
        Http::fake(['*' => Http::sequence()->push([], 503)->push(['accepted' => true], 200)->push(['accepted' => true], 200)]);
        $result = app(Outbox::class)->deliver(1);
        $this->assertSame(1, $result['failed']);
        $this->assertDatabaseHas('automation_events', ['id' => $routing->id, 'status' => 'pending', 'attempts' => 1]);
        $this->travel(61)->seconds();

        app(Outbox::class)->deliver(5);
        $this->assertDatabaseHas('automation_events', ['id' => $routing->id, 'status' => 'delivered', 'attempts' => 2]);
        $this->settings(['enabled' => false]);
        Http::preventStrayRequests();
        $this->assertTrue(app(Outbox::class)->deliver(2)['disabled']);
    }

    public function test_routing_uses_current_rules_version_membership_and_never_overwrites_manual_assignment(): void
    {
        $employee = $this->user('employee');
        $agent = $this->user('support_agent');
        $admin = $this->user('administrator');
        $team = (string) Str::uuid();
        DB::table('teams')->insert(['id' => $team, 'name' => 'Automation test team', 'active' => true, 'created_at' => now(), 'updated_at' => now()]);
        DB::table('team_members')->insert(['team_id' => $team, 'user_id' => $agent->id]);
        $rule = ['id' => 'help', 'enabled' => true, 'order' => 1, 'type' => 'internal_it', 'category_id' => null, 'priority' => 'critical', 'team_id' => $team, 'assignee_id' => $agent->id];
        $this->settings(['rules' => [$rule]]);
        $t = $this->ticket($employee);
        $event = DB::table('automation_events')->where('resource_id', $t->id)->where('workflow', 'routing')->value('id');
        $service = app(Integration::class);
        $this->assertCount(1, $service->prepare($event, 'routing')['rules']);
        $this->assertSame('succeeded', $service->route($event, 'help', 1)['result']);
        $this->assertSame('duplicate_event', $service->route($event, 'help', 1)['result']);
        $this->assertSame($agent->id, $t->fresh()->assignee_id);
        $this->assertSame(2, $t->fresh()->version);
        $other = $this->ticket($employee);
        app(TicketService::class)->assign($admin, $other->id, ['version' => 1, 'team_id' => $team, 'assignee_id' => $agent->id]);
        $id = DB::table('automation_events')->where('resource_id', $other->id)->where('workflow', 'routing')->value('id');
        $this->assertCount(0, $service->prepare($id, 'routing')['rules']);
        $this->assertSame('skipped', $service->route($id, 'help', 2)['result']);
        $third = $this->ticket($employee);
        DB::table('team_members')->where('user_id', $agent->id)->delete();
        $this->assertCount(0, $service->rules($third));
    }

    public function test_telegram_claims_are_unique_redacted_scoped_and_ambiguous_delivery_is_not_retried(): void
    {
        $d = ['id' => 'test-destination', 'enabled' => true, 'approved' => true, 'chat_id' => '-12345', 'types' => ['internal_it'], 'team_ids' => [], 'workflows' => ['critical', 'sla', 'daily']];
        $this->settings(['destinations' => [$d]]);
        $t = $this->ticket($this->user('employee'));
        $id = DB::table('automation_events')->where('resource_id', $t->id)->where('workflow', 'critical')->value('id');
        $service = app(Integration::class);
        $job = $service->claim($id, 'critical', $d['id']);
        $this->assertTrue($job['send']);
        $this->assertStringNotContainsString('Private', $job['text']);
        $this->assertFalse($service->claim($id, 'critical', $d['id'])['send']);
        $service->complete($job['job_id'], 'ambiguous');
        $this->assertFalse($service->claim($id, 'critical', $d['id'])['send']);
        $service->daily();
        $service->daily();
        $this->assertSame(1, DB::table('automation_events')->where('workflow', 'daily')->count());
        $d['approved'] = false;
        $this->settings(['destinations' => [$d]]);
        $this->assertSame([], $service->prepare($id, 'critical')['jobs']);
    }
}
