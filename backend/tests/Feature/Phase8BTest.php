<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\EnhancedReportService;
use App\Services\TicketService;
use Carbon\CarbonImmutable as Time;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Phase8BTest extends TestCase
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
        return User::create(['username' => $name, 'name' => $name, 'password_hash' => Hash::make('Knowledge test passphrase!'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    private function article(array $extra = []): array
    {
        return ['title' => 'Printer guide', 'slug' => 'printer-guide', 'summary' => 'Troubleshooting', 'body' => '<script>Never execute this plain text</script>', 'category_id' => DB::table('kb_categories')->value('id'), 'visibility' => 'internal', 'status' => 'published', ...$extra];
    }

    public function test_article_audiences_revisions_and_feedback_never_leak(): void
    {
        $owner = $this->user('owner', 'administrator');
        $employee = $this->user('employee', 'employee');
        $customer = $this->user('customer', 'customer');
        $this->getJson('/api/v1/knowledge/articles')->assertUnauthorized();
        Sanctum::actingAs($owner);
        $id = $this->postJson('/api/v1/knowledge/articles', $this->article())->assertCreated()->json('data.id');
        Sanctum::actingAs($customer);
        $this->getJson('/api/v1/knowledge/articles?search=Never')->assertOk()->assertJsonPath('total', 0);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertNotFound();
        Sanctum::actingAs($employee);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertOk()->assertJsonPath('article.body', '<script>Never execute this plain text</script>');
        $this->getJson('/api/v1/knowledge/articles/'.$id.'/revisions')->assertForbidden();
        Sanctum::actingAs($owner);
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 1, 'visibility' => 'public']))->assertOk();
        $this->assertDatabaseCount('kb_revisions', 2);
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 1]))->assertConflict();
        Sanctum::actingAs($customer);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertOk();
        $this->postJson('/api/v1/knowledge/articles/'.$id.'/feedback', ['helpful' => true])->assertNoContent();
        $this->postJson('/api/v1/knowledge/articles/'.$id.'/feedback', ['helpful' => false])->assertNoContent();
        $this->assertDatabaseCount('kb_feedback', 1);
        $this->getJson('/api/v1/knowledge/articles/'.$id.'/revisions')->assertForbidden();
        Sanctum::actingAs($owner);
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 2, 'visibility' => 'public', 'status' => 'archived']))->assertOk();
        Sanctum::actingAs($customer);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertNotFound();
        $this->postJson('/api/v1/knowledge/categories', ['name' => 'Unauthorized', 'active' => true])->assertForbidden();
    }

    public function test_agents_edit_only_their_own_articles_and_drafts_remain_private(): void
    {
        $agent = $this->user('agent', 'support_agent');
        $other = $this->user('other', 'support_agent');
        Sanctum::actingAs($agent);
        $id = $this->postJson('/api/v1/knowledge/articles', $this->article(['status' => 'draft']))->assertCreated()->json('data.id');
        Sanctum::actingAs($other);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertNotFound();
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 1]))->assertNotFound();
        Sanctum::actingAs($agent);
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 1]))->assertOk();
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 2]))->assertOk();
        $this->assertDatabaseCount('kb_revisions', 2);
        Sanctum::actingAs($other);
        $this->getJson('/api/v1/knowledge/articles/'.$id)->assertOk();
        $this->patchJson('/api/v1/knowledge/articles/'.$id, $this->article(['version' => 2]))->assertForbidden();
    }

    public function test_reports_use_completed_tracked_denominators_and_current_scope_with_honest_attribution(): void
    {
        $owner = $this->user('owner', 'administrator');
        $employee = $this->user('employee', 'employee');
        $other = $this->user('other', 'employee');
        $a1 = $this->user('agent1', 'support_agent');
        $a2 = $this->user('agent2', 'support_agent');
        DB::table('sla_policies')->where('priority', 'medium')->update(['active' => true, 'response_minutes' => 60, 'resolution_minutes' => 120, 'rules' => '[]', 'calendar' => json_encode(['timezone' => 'Asia/Manila', 'weekdays' => [1, 2, 3, 4, 5, 6, 7], 'start' => '09:00', 'end' => '17:00', 'always_open' => true])]);
        $service = app(TicketService::class);
        $create = function (User $requester, ?User $agent) use ($owner, $service) {
            return $service->create($owner, ['title' => 'Scoped incident', 'description' => 'Never include private details in reports', 'type' => 'internal_it', 'category_id' => DB::table('categories')->where('ticket_type', 'internal_it')->value('id'), 'requester_id' => $requester->id, 'assignee_id' => $agent?->id]);
        };
        $a = $create($employee, $a1);
        $b = $create($employee, $a1);
        $c = $create($employee, $a2);
        DB::table('sla_policies')->update(['active' => false]);
        $legacy = $create($employee, null);
        $create($other, null);
        DB::table('sla_policies')->where('priority', 'medium')->update(['active' => true]);
        $this->travelTo(Time::parse('2026-11-09T01:30:00Z'));
        $service->reply($a1, $a->id, ['version' => 1, 'body' => 'Responded']);
        $this->travelTo(Time::parse('2026-11-09T02:30:00Z'));
        $service->transition($a1, $a->id, ['version' => 2, 'status' => 'resolved', 'reason' => 'Fixed']);
        $service->reply($a1, $b->id, ['version' => 1, 'body' => 'Late response']);
        $this->travelTo(Time::parse('2026-11-09T02:40:00Z'));
        $service->assign($owner, $b->id, ['version' => 2, 'assignee_id' => $a2->id]);
        $this->travelTo(Time::parse('2026-11-09T03:30:00Z'));
        $service->transition($owner, $b->id, ['version' => 3, 'status' => 'resolved', 'reason' => 'Fixed late']);
        $service->transition($employee, $a->id, ['version' => 3, 'status' => 'open', 'reason' => 'Reopened']);
        $filter = ['from' => '2026-11-01T00:00:00+08:00', 'until' => '2026-12-01T00:00:00+08:00', 'interval' => 'week'];
        $reports = app(EnhancedReportService::class);
        $data = $reports->load($employee, $filter);
        $this->assertSame(4, $data['cohort_tickets']);
        $this->assertSame(3, $data['tickets_with_tracked_cycles']);
        $this->assertSame(1, $data['untracked_cycles']);
        $this->assertSame(50.0, $data['response']['compliance_percent']);
        $this->assertSame(50.0, $data['resolution']['compliance_percent']);
        $this->assertSame(2, $data['resolution']['completed']);
        $this->assertSame(2, $data['resolution']['ongoing']);
        $this->assertSame(1, $data['overdue_open_tickets']);
        $this->assertSame(1, $data['reopened_tickets']);
        $this->assertSame(2, $data['resolved_tickets_in_period']);
        $this->assertSame(2, $data['resolved_cycles_in_period']);
        $this->assertSame(2.0, $data['resolution']['average_business_hours']);
        $this->assertSame([], $data['agents']);
        $this->assertNull($data['backlog_history']);
        $global = $reports->load($owner, $filter);
        $agents = collect($global['agents'])->keyBy('id');
        $this->assertSame(1, $agents[$owner->id]['recorded_resolution_events']);
        $this->assertSame(0, $agents[$a2->id]['recorded_resolution_events']);
        $this->assertSame(2, $agents[$a2->id]['assigned_tickets_with_sla_breaches']);
        $this->assertSame(2.5, $agents[$a2->id]['average_business_resolution_hours_for_current_assignment']);
        DB::table('users')->where('id',$a2->id)->update(['name' => '=FORMULA']);
        $csv = $reports->csv($owner,$filter);
        $this->assertStringContainsString("'=FORMULA",$csv);
        $this->assertStringNotContainsString('Never include private details',$csv);
    }
}
