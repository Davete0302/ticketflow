<?php

namespace Tests\Feature;

use App\Models\Ticket;
use App\Models\User;
use App\Services\BusinessCalendar;
use App\Services\NotificationService;
use App\Services\SlaEngine;
use App\Services\TicketService;
use Carbon\CarbonImmutable as Time;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Phase8ATest extends TestCase
{
    use DatabaseMigrations;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed();
        config(['ticketflow.realtime_enabled' => false]);
        $this->travelTo(Time::parse('2026-11-09T01:00:00Z'));
    }

    protected function tearDown(): void
    {
        $this->travelBack();
        parent::tearDown();
    }

    private function user(string $name, string $role): User
    {
        return User::create(['name' => $name, 'username' => $name, 'password_hash' => Hash::make('Phase eight testing password!'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    private function policy(array $changes = []): void
    {
        DB::table('sla_policies')->where('priority', 'medium')->update(['active' => true, 'response_minutes' => 60, 'resolution_minutes' => 120, 'calendar' => json_encode(['timezone' => 'Asia/Manila', 'weekdays' => [1, 2, 3, 4, 5, 6, 7], 'start' => '09:00', 'end' => '17:00', 'always_open' => true]), ...$changes]);
    }

    private function ticket(User $actor, User $requester, ?User $agent = null): Ticket
    {
        return app(TicketService::class)->create($actor, ['title' => 'SLA fixture', 'description' => 'Fixture body must not enter notification payloads', 'type' => 'internal_it', 'priority' => 'medium', 'category_id' => DB::table('categories')->where('ticket_type', 'internal_it')->value('id'), 'requester_id' => $requester->id, 'assignee_id' => $agent?->id]);
    }

    public function test_calendar_weekends_outside_hours_and_dst_use_real_utc_seconds(): void
    {
        $calendar = app(BusinessCalendar::class);
        $manila = ['timezone' => 'Asia/Manila', 'weekdays' => [1, 2, 3, 4, 5], 'start' => '09:00', 'end' => '17:00', 'always_open' => false];
        $this->assertSame('2026-11-09T02:00:00+00:00', $calendar->deadline(Time::parse('2026-11-06T08:00:00Z'), 7200, $manila)->toIso8601String());
        $this->assertSame('2026-11-09T02:00:00+00:00', $calendar->deadline(Time::parse('2026-11-07T02:00:00Z'), 3600, $manila)->toIso8601String());
        $ny = ['timezone' => 'America/New_York', 'weekdays' => [7], 'start' => '01:00', 'end' => '04:00', 'always_open' => false];
        $this->assertSame('2026-03-08T08:00:00+00:00', $calendar->deadline(Time::parse('2026-03-08T06:00:00Z'), 7200, $ny)->toIso8601String());
        $ny['start'] = '00:00';
        $this->assertSame(18000, $calendar->seconds(Time::parse('2026-11-01T04:00:00Z'), Time::parse('2026-11-01T09:00:00Z'), $ny));
        $ny['always_open'] = true;
        $this->assertSame(82800, $calendar->seconds(Time::parse('2026-03-08T05:00:00Z'), Time::parse('2026-03-09T04:00:00Z'), $ny));
    }

    public function test_snapshot_pending_completion_breach_and_reopen_cycles(): void
    {
        $this->policy();
        $owner = $this->user('owner', 'administrator');
        $employee = $this->user('employee', 'employee');
        $service = app(TicketService::class);
        $ticket = $this->ticket($owner, $employee);
        $engine = app(SlaEngine::class);
        $this->assertSame('2026-11-09T02:00:00.000000Z', $engine->current($ticket)['response']['due_at']);
        $this->travel(30)->minutes();
        $ticket = $service->transition($owner, $ticket->id, ['version' => 1, 'status' => 'pending', 'reason' => 'Awaiting requester', 'awaiting_requester' => true]);
        $this->travel(60)->minutes();
        $ticket = $service->reply($employee, $ticket->id, ['version' => 2, 'body' => 'Requested details']);
        $this->assertSame('2026-11-09T03:00:00.000000Z', $engine->current($ticket)['response']['due_at']);
        $this->assertFalse($engine->current($ticket)['resolution']['paused']);
        $this->travel(15)->minutes();
        $ticket = $service->reply($owner, $ticket->id, ['version' => 3, 'body' => 'Investigating now']);
        DB::table('sla_policies')->where('priority', 'medium')->update(['response_minutes' => 5, 'resolution_minutes' => 5, 'revision' => 2]);
        $state = $engine->current($ticket);
        $this->assertSame(120, $state['resolution']['target_minutes']);
        $this->assertFalse($state['response']['breached']);
        $this->travel(90)->minutes();
        $ticket = $service->transition($owner, $ticket->id, ['version' => 4, 'status' => 'resolved', 'reason' => 'Completed']);
        $state = $engine->current($ticket);
        $this->assertTrue($state['resolution']['completed']);
        $this->assertTrue($state['resolution']['breached']);
        $this->assertSame(900, $state['resolution']['overdue_business_seconds']);
        $this->assertSame('2026-11-09T04:00:00.000000Z', $state['resolution']['breached_at']);
        $ticket = $service->transition($employee, $ticket->id, ['version' => 5, 'status' => 'open', 'reason' => 'Issue returned']);
        $state = $engine->current($ticket);
        $this->assertSame(2, $state['cycle']);
        $this->assertFalse($state['response']['required']);
        $this->assertSame(5, $state['resolution']['target_minutes']);
        $this->assertDatabaseCount('sla_applications', 2);
    }

    public function test_escalations_and_notifications_are_idempotent_and_scope_checked(): void
    {
        $this->policy(['response_minutes' => 1, 'resolution_minutes' => 2, 'rules' => json_encode([['kind' => 'response_breached', 'minutes' => 0, 'enabled' => true], ['kind' => 'resolution_breached', 'minutes' => 0, 'enabled' => true]])]);
        $owner = $this->user('owner', 'administrator');
        $employee = $this->user('employee', 'employee');
        $agent = $this->user('agent', 'support_agent');
        $other = $this->user('other', 'employee');
        $ticket = $this->ticket($owner, $employee, $agent);
        $baseline = DB::table('in_app_notifications')->count();
        $engine = app(SlaEngine::class);
        $this->travel(3)->minutes();
        for ($i = 0; $i < 2; $i++) {
            DB::transaction(fn () => $engine->sync(Ticket::whereKey($ticket->id)->lockForUpdate()->firstOrFail()));
        }$this->assertDatabaseCount('sla_escalations', 2);
        $this->assertDatabaseCount('in_app_notifications', $baseline + 4);
        $notify = app(NotificationService::class);
        DB::transaction(function () use ($notify, $ticket) {
            $notify->notify($ticket, 'internal_note', 'New internal note', 'fixed-event', true);
            $notify->notify($ticket, 'internal_note', 'New internal note', 'fixed-event', true);
        });
        $this->assertDatabaseCount('in_app_notifications', $baseline + 6);
        $this->assertSame(0, $notify->visible($employee)->where('kind', 'internal_note')->count());
        $oldId = $notify->visible($agent)->value('n.id');
        app(TicketService::class)->assign($owner, $ticket->id, ['version' => 1, 'assignee_id' => null, 'team_id' => null]);
        $this->assertSame(0, $notify->visible($agent)->count());
        Sanctum::actingAs($agent);
        $this->getJson('/api/v1/notifications/unread-count')->assertJsonPath('unread', 0);
        $this->postJson('/api/v1/notifications/'.$oldId.'/read')->assertNotFound();
        Sanctum::actingAs($other);
        $this->getJson('/api/v1/tickets/'.$ticket->id.'/sla')->assertNotFound();
        $this->getJson('/api/v1/sla-policies')->assertForbidden();
        $this->assertFalse(str_contains(json_encode(DB::table('in_app_notifications')->get()),'Fixture body'));
    }
}
