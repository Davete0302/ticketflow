<?php

namespace Tests\Feature;

use App\Events\WorkspaceChanged;
use App\Models\User;
use App\Services\Realtime;
use App\Services\TicketService;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\Broadcast;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Tests\TestCase;

class Phase7RealtimeTest extends TestCase
{
    use DatabaseMigrations;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed();
        config(['ticketflow.realtime_enabled' => true, 'broadcasting.default' => 'reverb', 'broadcasting.connections.reverb.key' => 'test-key', 'broadcasting.connections.reverb.secret' => 'test-secret', 'broadcasting.connections.reverb.app_id' => 'test-app']);
        require base_path('routes/channels.php');
    }

    private function user(string $name, string $role = 'employee'): User
    {
        return User::create(['name' => $name, 'username' => $name, 'password_hash' => Hash::make('Testing phase seven password'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    private function create(User $actor, User $requester)
    {
        return app(TicketService::class)->create($actor, ['title' => 'Never broadcast this title', 'description' => 'Never broadcast this description', 'type' => 'internal_it', 'category_id' => DB::table('categories')->where('ticket_type', 'internal_it')->value('id'), 'requester_id' => $requester->id]);
    }

    private function channels(WorkspaceChanged $event): array
    {
        return array_map(fn ($channel) => $channel->name, $event->broadcastOn());
    }

    public function test_private_subscription_requires_the_same_active_user_and_live_token(): void
    {
        $user = $this->user('employee');
        $other = $this->user('other');
        $token = $user->createToken('test');
        $otherToken = $user->createToken('another');
        $channel = 'private-users.'.$user->id.'.'.$token->accessToken->id;
        $this->postJson('/api/v1/broadcasting/auth', ['socket_id' => '1.2', 'channel_name' => $channel])->assertUnauthorized();
        app('auth')->forgetGuards();
        $this->withToken($token->plainTextToken)->postJson('/api/v1/broadcasting/auth', ['socket_id' => '1.2', 'channel_name' => $channel])->assertOk()->assertJsonStructure(['auth']);
        $this->postJson('/api/v1/broadcasting/auth', ['socket_id' => '1.2', 'channel_name' => 'private-users.'.$other->id.'.'.$token->accessToken->id])->assertForbidden();
        $this->postJson('/api/v1/broadcasting/auth', ['socket_id' => '1.2', 'channel_name' => 'private-users.'.$user->id.'.'.$otherToken->accessToken->id])->assertForbidden();
        $user->update(['active' => false]);
        app('auth')->forgetGuards();
        $this->postJson('/api/v1/broadcasting/auth', ['socket_id' => '1.2', 'channel_name' => $channel])->assertUnauthorized();
    }

    public function test_fanout_uses_fresh_scope_internal_visibility_and_unexpired_tokens(): void
    {
        $owner = $this->user('owner', 'administrator');
        $employee = $this->user('employee');
        $other = $this->user('other');
        $agent = $this->user('agent', 'support_agent');
        $tokens = [];
        foreach ([$owner, $employee, $other, $agent] as $user) {
            $tokens[$user->id] = $user->createToken('test', ['*'], now()->addHour())->accessToken;
        }
        Event::fake([WorkspaceChanged::class]);
        $ticket = $this->create($owner, $employee);
        Event::assertDispatched(WorkspaceChanged::class, function ($event) use ($owner, $employee, $tokens, $ticket) {
            $channels = $this->channels($event);
            sort($channels);
            $expected = ['private-users.'.$owner->id.'.'.$tokens[$owner->id]->id, 'private-users.'.$employee->id.'.'.$tokens[$employee->id]->id];
            sort($expected);

            return $channels === $expected && array_keys($event->broadcastWith()) === ['event_id', 'resource', 'id', 'version'] && $event->broadcastWith()['id'] === $ticket->id;
        });
        Event::fake([WorkspaceChanged::class]);
        app(TicketService::class)->reply($owner, $ticket->id, ['version' => 1, 'body' => 'Never send this private note', 'internal' => true]);
        Event::assertDispatched(WorkspaceChanged::class, fn ($event) => $this->channels($event) === ['private-users.'.$owner->id.'.'.$tokens[$owner->id]->id]);
        $team = (string) Str::uuid();
        DB::table('teams')->insert(['id' => $team, 'name' => 'Support', 'active' => true, 'created_at' => now(), 'updated_at' => now()]);
        DB::table('team_members')->insert(['team_id' => $team, 'user_id' => $agent->id]);
        $ticket->update(['team_id' => $team]);
        Event::fake([WorkspaceChanged::class]);
        Realtime::ticket($ticket->id);
        Event::assertDispatched(WorkspaceChanged::class, fn ($event) => in_array('private-users.'.$agent->id.'.'.$tokens[$agent->id]->id, $this->channels($event), true));
        DB::table('team_members')->where('team_id', $team)->delete();
        $tokens[$owner->id]->update(['expires_at' => now()->subMinute()]);
        Event::fake([WorkspaceChanged::class]);
        Realtime::ticket($ticket->id);
        Event::assertDispatched(WorkspaceChanged::class, fn ($event) => $this->channels($event) === ['private-users.'.$employee->id.'.'.$tokens[$employee->id]->id]);
    }

    public function test_rollback_never_dispatches_and_broadcast_outage_does_not_undo_writes(): void
    {
        $owner = $this->user('owner', 'administrator');
        $owner->createToken('test');
        $dispatcher = Event::getFacadeRoot();
        Event::fake([WorkspaceChanged::class]);
        DB::beginTransaction();
        $this->create($owner, $owner);
        Event::assertNotDispatched(WorkspaceChanged::class);
        DB::rollBack();
        Event::assertNotDispatched(WorkspaceChanged::class);
        $this->assertDatabaseCount('tickets', 0);
        Event::swap($dispatcher);
        Broadcast::shouldReceive('queue')->once()->andThrow(new \RuntimeException('Realtime offline'));
        $ticket = $this->create($owner, $owner);
        $this->assertDatabaseHas('tickets',['id' => $ticket->id, 'version' => 1]);
        $this->assertDatabaseCount('ticket_activity',1);
    }
}
