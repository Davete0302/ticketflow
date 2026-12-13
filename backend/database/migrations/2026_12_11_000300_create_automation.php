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
        Schema::create('automation_settings', function (Blueprint $t) {
            $t->unsignedInteger('id')->primary();
            $t->boolean('enabled')->default(false);
            $t->json('configuration');
            $t->unsignedInteger('version')->default(1);
            $t->timestamps();
        });
        DB::table('automation_settings')->insert(['id' => 1, 'enabled' => false, 'configuration' => json_encode(['workflows' => ['routing' => false, 'critical' => false, 'sla' => false, 'daily' => false], 'rules' => [], 'destinations' => [], 'daily_time' => '08:00', 'web_url' => 'http://127.0.0.1:5173', 'ready' => false]), 'version' => 1, 'created_at' => now(), 'updated_at' => now()]);
        Schema::create('automation_events', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('dedup', 64)->unique();
            $t->string('workflow', 16);
            $t->string('type', 60);
            $t->string('resource_id', 64);
            $t->json('payload');
            $t->string('status', 16)->default('pending');
            $t->unsignedInteger('attempts')->default(0);
            $t->unsignedInteger('attempt_limit')->default(5);
            $t->timestamp('next_retry_at')->nullable();
            $t->string('last_result', 40)->nullable();
            $t->timestamps();
            $t->index(['status', 'next_retry_at', 'created_at']);
        });
        Schema::create('automation_nonces', function (Blueprint $t) {
            $t->string('id', 64)->primary();
            $t->timestamp('expires_at')->index();
        });
        Schema::create('automation_executions', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->uuid('event_id')->nullable()->index();
            $t->string('workflow', 40);
            $t->string('execution_id', 80);
            $t->string('source_workflow', 80)->nullable();
            $t->string('status', 40);
            $t->unsignedInteger('attempt')->default(1);
            $t->timestamp('created_at')->index();
            $t->unique(['workflow', 'execution_id', 'status']);
        });
        Schema::create('automation_actions', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('dedup', 64)->unique();
            $t->uuid('event_id')->index();
            $t->string('destination_id', 64)->nullable();
            $t->string('status', 40);
            $t->timestamp('created_at');
            $t->timestamp('updated_at');
        });
        $role = DB::table('roles')->where('code', 'automation')->value('id') ?? (string) Str::uuid();
        DB::table('roles')->insertOrIgnore(['id' => $role, 'code' => 'automation', 'name' => 'Automation service (no interactive sign-in)']);
        DB::table('permissions')->insertOrIgnore(['id' => (string) Str::uuid(), 'code' => 'tickets.assign', 'description' => 'tickets.assign', 'created_at' => now(), 'updated_at' => now()]);
        $p = DB::table('permissions')->where('code', 'tickets.assign')->value('id');
        if ($p) {
            DB::table('role_permissions')->insertOrIgnore(['role_id' => $role, 'permission_id' => $p]);
        }
        DB::table('users')->insertOrIgnore(['id' => (string) Str::uuid(), 'username' => 'ticketflow_automation', 'name' => 'TicketFlow Automation', 'password_hash' => password_hash(bin2hex(random_bytes(48)), PASSWORD_BCRYPT), 'role_id' => $role, 'active' => true, 'must_change_password' => false, 'created_at' => now(), 'updated_at' => now()]);
    }

    public function down(): void
    {
        foreach (['automation_actions', 'automation_executions', 'automation_nonces', 'automation_events', 'automation_settings'] as $table) {
            Schema::dropIfExists($table);
        } /* Preserve service identity referenced by ticket audit history. */
    }
};
