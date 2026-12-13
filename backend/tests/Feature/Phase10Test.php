<?php

namespace Tests\Feature;

use App\Models\Ticket;
use App\Models\User;
use App\Services\AI\Assistant;
use App\Services\AI\Context;
use App\Services\AI\Settings;
use App\Services\Automation\Signature;
use App\Services\TicketService;
use Illuminate\Foundation\Testing\DatabaseMigrations;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Phase10Test extends TestCase
{
    use DatabaseMigrations;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed();
        config(['ticketflow.realtime_enabled' => false, 'automation.secret' => str_repeat('AI-test-key', 8), 'automation.key_id' => 'ai-test']);
        $s = Settings::get();
        unset($s['version']);
        $s['enabled'] = true;
        DB::table('ai_settings')->where('id', 1)->update(['configuration' => json_encode($s)]);
    }

    private function user(string $name, string $role): User
    {
        return User::create(['username' => $name, 'name' => $name, 'password_hash' => Hash::make('A fixture passphrase only!'), 'role_id' => DB::table('roles')->where('code', $role)->value('id'), 'active' => true, 'must_change_password' => false]);
    }

    private function ticket(User $u): Ticket
    {
        return app(TicketService::class)->create($u, ['title' => 'Printer offline', 'description' => 'Printer is offline. password=privatevalue contact me@example.com', 'type' => $u->roleCode() === 'customer' ? 'customer_support' : 'internal_it', 'category_id' => DB::table('categories')->where('ticket_type', $u->roleCode() === 'customer' ? 'customer_support' : 'internal_it')->value('id')]);
    }

    private function article(User $author, string $visibility, string $status = 'published'): string
    {
        $id = (string) Str::uuid();
        DB::table('kb_articles')->insert(['id' => $id, 'title' => 'Printer offline help', 'slug' => 'printer-'.Str::random(8), 'summary' => 'Printer steps', 'body' => 'Use the published printer guide.', 'category_id' => DB::table('kb_categories')->value('id'), 'visibility' => $visibility, 'status' => $status, 'author_id' => $author->id, 'editor_id' => $author->id, 'version' => 1, 'created_at' => now(), 'updated_at' => now(), 'published_at' => now()]);

        return $id;
    }

    private function classification(Ticket $t): array
    {
        return ['ticket_type' => $t->type, 'category_id' => $t->category_id, 'priority' => 'high', 'tags' => ['printer'], 'explanation' => 'Reported printer outage.', 'evidence' => ['Printer is offline.'], 'sentiment' => 'unclear', 'urgency' => []];
    }

    public function test_scope_redaction_public_sources_and_independent_signed_ai_identity(): void
    {
        $admin = $this->user('admin', 'administrator');
        $customer = $this->user('customer', 'customer');
        $other = $this->user('other', 'customer');
        $t = $this->ticket($customer);
        $this->ticket($other);
        $internal = $this->article($admin, 'internal');
        $public = $this->article($admin, 'public');
        $this->article($admin, 'customer', 'draft');
        DB::table('comments')->insert(['id' => (string) Str::uuid(), 'ticket_id' => $t->id, 'author_id' => $admin->id, 'body' => 'Internal confidential note', 'visibility' => 'internal', 'created_at' => now(), 'updated_at' => now()]);
        Sanctum::actingAs($other);
        $this->postJson('/api/v1/tickets/'.$t->id.'/ai/summarize')->assertNotFound();
        Sanctum::actingAs($customer);
        $this->postJson('/api/v1/tickets/'.$t->id.'/ai/classify')->assertForbidden();
        $r = app(Assistant::class)->enqueue($customer, $t, 'summary');
        $context = app(Context::class)->build($r);
        $encoded = json_encode($context);
        $this->assertStringNotContainsString('privatevalue', $encoded);
        $this->assertStringNotContainsString('me@example.com', $encoded);
        $this->assertStringNotContainsString('Internal confidential', $encoded);
        $this->assertSame([$public], array_column($context['manifest']['articles'], 'id'));
        $path = '/api/v1/ai/integration/claim';
        $data = ['request_id' => $r->id];
        $body = json_encode($data);
        $headers = Signature::headers('POST', $path, $body);
        $response = $this->call('POST', $path, [], [], [], ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json', ...collect($headers)->mapWithKeys(fn ($v, $k) => ['HTTP_'.str_replace('-', '_', strtoupper($k)) => $v])->all()], $body);
        $response->assertOk()->assertJsonPath('run', true);
        $this->assertFalse((bool) DB::table('automation_settings')->value('enabled'));
    }

    public function test_invalid_structured_output_and_fabricated_article_references_are_discarded(): void
    {
        $u = $this->user('admin', 'administrator');
        $t = $this->ticket($u);
        $service = app(Assistant::class);
        $r = $service->enqueue($u, $t, 'classify');
        $service->claim($r->id);
        $bad = $this->classification($t);
        $bad['category_id'] = (string) Str::uuid();
        $this->assertSame('failed', $service->finish($r->id, ['output' => $bad])['result']);
        $this->assertDatabaseCount('ai_recommendations', 0);
        $r = $service->enqueue($u, null, 'ask', ['question' => 'Printer issue']);
        $service->claim($r->id);
        $this->assertSame('failed', $service->finish($r->id, ['output' => ['answer' => 'Invented', 'insufficient_evidence' => false, 'citations' => [['id' => (string) Str::uuid(), 'version' => 1]]]])['result']);
        $this->assertDatabaseCount('ai_recommendations', 0);
    }

    public function test_explicit_approval_uses_ticket_services_and_rejects_duplicate_or_stale_mutations(): void
    {
        $u = $this->user('admin', 'administrator');
        $t = $this->ticket($u);
        $service = app(Assistant::class);
        $r = $service->enqueue($u, $t, 'classify');
        $service->claim($r->id);
        $this->assertSame('completed', $service->finish($r->id, ['output' => $this->classification($t)])['result']);
        $this->assertSame('medium', $t->fresh()->priority);
        $this->assertSame('duplicate_or_terminal', $service->finish($r->id, ['output' => $this->classification($t)])['result']);
        $rec = DB::table('ai_recommendations')->where('request_id', $r->id)->value('id');
        Sanctum::actingAs($u);
        $url = '/api/v1/ai/recommendations/'.$rec.'/accept';
        $this->postJson($url, ['version' => 1, 'fields' => ['priority']])->assertOk();
        $this->assertSame('high', $t->fresh()->priority);
        $this->assertSame(2, $t->fresh()->version);
        $this->postJson($url, ['version' => 1, 'fields' => ['priority']])->assertConflict();
        $this->assertDatabaseCount('ai_reviews', 1);
        $r = $service->enqueue($u, $t->fresh(), 'classify');
        $service->claim($r->id);
        $service->finish($r->id, ['output' => $this->classification($t)]);
        $rec = DB::table('ai_recommendations')->where('request_id', $r->id)->value('id');
        app(TicketService::class)->edit($u, $t->id, ['version' => 2, 'title' => 'Printer updated', 'description' => 'New evidence', 'category_id' => $t->category_id, 'priority' => 'high']);
        $this->postJson('/api/v1/ai/recommendations/'.$rec.'/accept', ['version' => 3, 'fields' => ['priority']])->assertConflict();
        $this->assertNull($service->show($u, $r->fresh())['recommendation']['result']);
    }

    public function test_knowledge_answers_require_retrieved_citations_and_revalidate_withdrawn_sources(): void
    {
        $u = $this->user('admin', 'administrator');
        $id = $this->article($u, 'public');
        $service = app(Assistant::class);
        $r = $service->enqueue($u, null, 'ask', ['question' => 'Printer offline']);
        $service->claim($r->id);
        $this->assertSame('completed', $service->finish($r->id, ['output' => ['answer' => 'Consult the published guide.', 'insufficient_evidence' => false, 'citations' => [['id' => $id, 'version' => 1]]]])['result']);
        $view = $service->show($u, $r->fresh());
        $this->assertNotNull($view['recommendation']['result']);
        DB::table('kb_articles')->where('id', $id)->update(['status' => 'archived', 'version' => 2]);
        $this->assertNull($service->show($u, $r->fresh())['recommendation']['result']);
        $r = $service->enqueue($u, null, 'ask', ['question' => 'Unmatched zebras']);
        $service->claim($r->id);
        $service->finish($r->id, ['output' => ['answer' => 'Guessing is wrong', 'insufficient_evidence' => true, 'citations' => []]]);
        $this->assertStringContainsString('Insufficient', $service->show($u, $r->fresh())['recommendation']['result']['answer']);
    }

    public function test_classification_accepts_verbatim_quoted_evidence(): void
    {
        $u = $this->user('quoted-admin', 'administrator');
        $t = $this->ticket($u);
        $t->update(['description' => 'The printer displays "Paper jam". A restart did not help.']);
        $service = app(Assistant::class);
        $r = $service->enqueue($u, $t->fresh(), 'classify');
        $service->claim($r->id);
        $output = $this->classification($t);
        $output['evidence'] = ['The printer displays "Paper jam".'];
        $this->assertSame('completed', $service->finish($r->id, ['output' => $output])['result']);
        $this->assertSame('medium', $t->fresh()->priority);
    }
}
