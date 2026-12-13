<?php

namespace Tests\Feature;

use App\Models\Ticket;
use App\Models\User;
use App\Services\TicketService;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Phase5Test extends TestCase
{
    use RefreshDatabase;

    private function account(string $name, string $role): User
    {
        return User::create(['name' => $name, 'username' => $name, 'password_hash' => Hash::make('A phase five test password!'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed();
    }

    private function ticket(User $actor, ?User $requester = null): Ticket
    {
        return app(TicketService::class)->create($actor, ['title' => 'Private incident', 'description' => 'A private ticket description', 'type' => 'internal_it', 'category_id' => DB::table('categories')->where('ticket_type', 'internal_it')->value('id'), 'requester_id' => $requester?->id ?? $actor->id]);
    }

    public function test_login_password_and_revoked_tokens(): void
    {
        $user = $this->account('owner', 'administrator');
        $this->postJson('/api/v1/login', ['identity' => 'owner', 'password' => 'wrong'])->assertUnprocessable();
        $token = $this->postJson('/api/v1/login', ['identity' => 'owner', 'password' => 'A phase five test password!'])->assertOk()->json('token');
        $this->withToken($token)->getJson('/api/v1/me')->assertOk()->assertJsonPath('user.username', 'owner')->assertJsonMissingPath('user.password_hash');
        $this->withToken($token)->postJson('/api/v1/password', ['current' => 'A phase five test password!', 'password' => 'A changed phase five password!'])->assertOk();
        $this->withToken($token)->postJson('/api/v1/logout')->assertNoContent();
        app('auth')->forgetGuards();
        $this->withToken($token)->getJson('/api/v1/me')->assertUnauthorized();
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_requester_team_and_internal_attachment_authorization(): void
    {
        Storage::fake('local');
        $owner = $this->account('owner', 'administrator');
        $employee = $this->account('employee', 'employee');
        $other = $this->account('other', 'employee');
        $agent = $this->account('agent', 'support_agent');
        $ticket = $this->ticket($owner, $employee);
        $service = app(TicketService::class);
        $ticket = $service->reply($owner, $ticket->id, ['version' => 1, 'body' => 'Private internal note', 'internal' => true]);
        Sanctum::actingAs($other);
        $this->getJson('/api/v1/tickets/'.$ticket->id)->assertNotFound();
        $this->getJson('/api/v1/tickets')->assertJsonPath('total', 0);
        Sanctum::actingAs($employee);
        $this->getJson('/api/v1/tickets/'.$ticket->id)->assertOk()->assertJsonCount(0, 'comments')->assertJsonMissing(['description' => 'Internal note added.']);
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 2, 'status' => 'resolved', 'reason' => 'Unauthorized'])->assertForbidden();
        $fileId = (string) Str::uuid();
        $key = $fileId.'.txt';
        Storage::disk('local')->put('attachments/'.$key, 'private');
        DB::table('attachments')->insert(['id' => $fileId, 'ticket_id' => $ticket->id, 'uploader_id' => $owner->id, 'original_name' => 'private.txt', 'storage_key' => $key, 'mime_type' => 'text/plain', 'byte_size' => 7, 'sha256' => hash('sha256', 'private'), 'visibility' => 'internal', 'state' => 'ready', 'created_at' => now(), 'updated_at' => now()]);
        $this->get('/api/v1/attachments/'.$fileId, ['Accept' => 'application/json'])->assertNotFound();
        Sanctum::actingAs($agent);
        $this->getJson('/api/v1/tickets/'.$ticket->id)->assertNotFound();
        $team = (string) Str::uuid();
        DB::table('teams')->insert(['id' => $team, 'name' => 'Support', 'active' => true, 'created_at' => now(), 'updated_at' => now()]);
        DB::table('team_members')->insert(['team_id' => $team, 'user_id' => $agent->id]);
        $ticket->unsetRelation('reply_result');
        $ticket->update(['team_id' => $team]);
        $this->getJson('/api/v1/tickets/'.$ticket->id)->assertOk()->assertJsonCount(1, 'comments');
        $this->get('/api/v1/attachments/'.$fileId)->assertOk()->assertContent('private');
        DB::table('team_members')->where('team_id', $team)->delete();
        $this->getJson('/api/v1/tickets/'.$ticket->id)->assertNotFound();
    }

    public function test_transactional_lifecycle_versions_and_reopening_window(): void
    {
        $owner = $this->account('owner', 'administrator');
        $employee = $this->account('employee', 'employee');
        $service = app(TicketService::class);
        $ticket = $this->ticket($owner, $employee);
        Sanctum::actingAs($owner);
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 1, 'status' => 'pending', 'reason' => 'Need details'])->assertOk();
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 1, 'status' => 'resolved', 'reason' => 'Stale'])->assertConflict();
        Sanctum::actingAs($employee);
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/comments', ['version' => 2, 'body' => 'Here are the details'])->assertOk()->assertJsonStructure(['comment_id']);
        $this->assertDatabaseHas('tickets', ['id' => $ticket->id, 'status' => 'open', 'version' => 3]);
        $this->assertNotNull(DB::table('sla_pauses')->where('ticket_id', $ticket->id)->value('ended_at'));
        Sanctum::actingAs($owner);
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 3, 'status' => 'resolved', 'reason' => 'Fixed'])->assertOk();
        $this->travel(8)->days();
        Sanctum::actingAs($employee);
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 4, 'status' => 'open', 'reason' => 'Still broken'])->assertUnprocessable();
        $this->travelBack();
        $this->postJson('/api/v1/tickets/'.$ticket->id.'/transition', ['version' => 4, 'status' => 'open', 'reason' => 'Still broken'])->assertOk();
        $this->assertDatabaseCount('sla_cycles', 2);
        DB::unprepared("CREATE TRIGGER reject_activity BEFORE INSERT ON ticket_activity BEGIN SELECT RAISE(ABORT,'rollback fixture'); END");
        try {
            $service->transition($owner, $ticket->id, ['version' => 5, 'status' => 'resolved', 'reason' => 'Must roll back']);
            $this->fail('Expected transaction failure.');
        } catch (QueryException) {
        }
        $this->assertDatabaseHas('tickets', ['id' => $ticket->id, 'status' => 'open', 'version' => 5]);
        $this->assertNull(DB::table('ticket_sla')->where('ticket_id',$ticket->id)->value('resolved_at'));
    }
}
