<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('sla_policies', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('name', 100);
            $t->string('ticket_type', 30);
            $t->string('priority', 20);
            $t->foreignUuid('team_id')->nullable()->constrained();
            $t->string('scope_key', 100)->unique();
            $t->boolean('active')->default(false);
            $t->unsignedInteger('revision')->default(1);
            $t->unsignedInteger('response_minutes');
            $t->unsignedInteger('resolution_minutes');
            $t->json('calendar');
            $t->json('rules');
            $t->timestamps(6);
        });
        Schema::create('sla_applications', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('ticket_id')->constrained();
            $t->foreignUuid('policy_id')->constrained('sla_policies');
            $t->unsignedInteger('cycle');
            $t->json('snapshot');
            $t->timestamp('started_at', 6);
            $t->boolean('response_required');
            $t->timestamp('response_due_at', 6)->nullable();
            $t->timestamp('resolution_due_at', 6);
            $t->timestamp('response_breached_at', 6)->nullable();
            $t->timestamp('resolution_breached_at', 6)->nullable();
            $t->boolean('active')->default(true);
            $t->timestamp('next_check_at', 6)->index();
            $t->unique(['ticket_id', 'cycle']);
            $t->index(['active', 'next_check_at']);
        });
        Schema::create('sla_escalations', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('application_id')->constrained('sla_applications');
            $t->string('rule_key', 40);
            $t->json('rule_snapshot');
            $t->timestamp('occurred_at', 6);
            $t->unique(['application_id', 'rule_key']);
        });
        Schema::create('in_app_notifications', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('recipient_id')->constrained('users');
            $t->foreignUuid('ticket_id')->constrained();
            $t->string('kind', 60);
            $t->string('title', 150);
            $t->string('visibility', 10);
            $t->string('source_key', 64);
            $t->timestamp('read_at', 6)->nullable();
            $t->timestamp('created_at', 6);
            $t->unique(['recipient_id', 'source_key']);
            $t->index(['recipient_id', 'read_at', 'created_at']);
        });
        foreach (['low' => [480, 2880], 'medium' => [240, 1440], 'high' => [60, 480], 'critical' => [15, 120]] as $priority => $targets) {
            DB::table('sla_policies')->insert(['id' => (string) Str::uuid(), 'name' => ucfirst($priority).' — editable example', 'ticket_type' => 'both', 'priority' => $priority, 'scope_key' => 'global:both:'.$priority, 'active' => false, 'revision' => 1, 'response_minutes' => $targets[0], 'resolution_minutes' => $targets[1], 'calendar' => json_encode(['timezone' => 'Asia/Manila', 'weekdays' => [1, 2, 3, 4, 5], 'start' => '09:00', 'end' => '17:00', 'always_open' => false]), 'rules' => json_encode([['kind' => 'response_approaching', 'minutes' => 15, 'enabled' => true], ['kind' => 'resolution_approaching', 'minutes' => 30, 'enabled' => true], ['kind' => 'response_breached', 'minutes' => 0, 'enabled' => true], ['kind' => 'resolution_breached', 'minutes' => 0, 'enabled' => true]]), 'created_at' => now(), 'updated_at' => now()]);
        }
    }

    public function down(): void
    {
        foreach (['in_app_notifications', 'sla_escalations', 'sla_applications', 'sla_policies'] as $table) {
            Schema::dropIfExists($table);
        }
    }
};
