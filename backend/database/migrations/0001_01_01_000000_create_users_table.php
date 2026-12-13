<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('roles')) {
            Schema::create('roles', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('code', 40)->unique();
                $t->string('name', 100);
                $t->timestamps(6);
            });
        }
        if (! Schema::hasTable('permissions')) {
            Schema::create('permissions', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('code', 80)->unique();
                $t->string('description');
                $t->timestamps(6);
            });
        }
        if (! Schema::hasTable('role_permissions')) {
            Schema::create('role_permissions', function (Blueprint $t) {
                $t->foreignUuid('role_id')->constrained();
                $t->foreignUuid('permission_id')->constrained();
                $t->primary(['role_id', 'permission_id']);
            });
        }
        if (! Schema::hasTable('users')) {
            Schema::create('users', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('username', 100)->unique();
                $t->string('email')->nullable()->unique();
                $t->string('name', 100);
                $t->string('password_hash');
                $t->foreignUuid('role_id')->constrained();
                $t->boolean('active')->default(true);
                $t->boolean('must_change_password')->default(false);
                $t->timestamp('last_login_at', 6)->nullable();
                $t->timestamps(6);
                $t->index(['role_id', 'active']);
            });
        }
        if (! Schema::hasTable('personal_access_tokens')) {
            Schema::create('personal_access_tokens', function (Blueprint $t) {
                $t->id();
                $t->uuidMorphs('tokenable');
                $t->text('name');
                $t->string('token', 64)->unique();
                $t->text('abilities')->nullable();
                $t->timestamp('last_used_at')->nullable();
                $t->timestamp('expires_at')->nullable()->index();
                $t->timestamps();
            });
        }
        if (! Schema::hasTable('teams')) {
            Schema::create('teams', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('name', 80)->unique();
                $t->boolean('active');
                $t->timestamps(6);
            });
        }
        if (! Schema::hasTable('team_members')) {
            Schema::create('team_members', function (Blueprint $t) {
                $t->foreignUuid('team_id')->constrained();
                $t->foreignUuid('user_id')->constrained();
                $t->primary(['team_id', 'user_id']);
                $t->index('user_id');
            });
        }
        if (! Schema::hasTable('categories')) {
            Schema::create('categories', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('name', 80);
                $t->string('ticket_type', 30);
                $t->foreignUuid('default_team_id')->nullable()->constrained('teams');
                $t->boolean('active');
                $t->timestamps(6);
                $t->unique(['name', 'ticket_type']);
            });
        }
        if (! Schema::hasTable('ticket_sequences')) {
            Schema::create('ticket_sequences', function (Blueprint $t) {
                $t->string('scope', 30)->primary();
                $t->unsignedBigInteger('next_value');
            });
        }
        DB::table('ticket_sequences')->insertOrIgnore([['scope' => 'server', 'next_value' => 1], ['scope' => 'administration', 'next_value' => 1]]);
        if (! Schema::hasTable('tickets')) {
            Schema::create('tickets', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('reference', 40)->unique();
                $t->string('title', 200);
                $t->text('description');
                $t->string('type', 30);
                $t->foreignUuid('category_id')->constrained();
                $t->string('priority', 20);
                $t->foreignUuid('requester_id')->constrained('users');
                $t->foreignUuid('creator_id')->constrained('users');
                $t->foreignUuid('assignee_id')->nullable()->constrained('users');
                $t->foreignUuid('team_id')->nullable()->constrained();
                $t->string('status', 20);
                $t->unsignedInteger('version')->default(1);
                foreach (['resolved', 'closed', 'cancelled', 'reopened'] as $event) {
                    $t->timestamp($event.'_at', 6)->nullable();
                }$t->timestamps(6);
                foreach ([['requester_id', 'created_at', 'id'], ['assignee_id', 'status', 'updated_at', 'id'], ['team_id', 'status', 'updated_at', 'id'], ['status', 'priority', 'created_at', 'id'], ['category_id', 'created_at', 'id'], ['type', 'status', 'created_at', 'id']] as $index) {
                    $t->index($index);
                }
            });
        }
        if (! Schema::hasTable('comments')) {
            Schema::create('comments', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->foreignUuid('ticket_id')->constrained();
                $t->foreignUuid('author_id')->constrained('users');
                $t->text('body');
                $t->string('visibility', 10);
                $t->timestamps(6);
                $t->index(['ticket_id', 'created_at', 'id']);
            });
        }
        if (! Schema::hasTable('attachments')) {
            Schema::create('attachments', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->foreignUuid('ticket_id')->constrained();
                $t->foreignUuid('comment_id')->nullable()->constrained('comments');
                $t->foreignUuid('uploader_id')->constrained('users');
                $t->string('original_name', 180);
                $t->string('storage_key', 80)->unique();
                $t->string('mime_type', 100);
                $t->unsignedInteger('byte_size');
                $t->string('sha256', 64);
                $t->string('visibility', 10);
                $t->string('state', 10);
                $t->timestamps(6);
                $t->index(['ticket_id', 'state', 'created_at', 'id']);
            });
        }
        if (! Schema::hasTable('ticket_activity')) {
            Schema::create('ticket_activity', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->foreignUuid('ticket_id')->constrained();
                $t->foreignUuid('actor_id')->nullable()->constrained('users');
                $t->string('actor_kind', 20);
                $t->string('action', 60);
                $t->timestamp('occurred_at', 6);
                $t->json('old_values_json')->nullable();
                $t->json('new_values_json')->nullable();
                $t->text('description');
                $t->string('visibility', 10);
                $t->index(['ticket_id', 'occurred_at', 'id']);
            });
        }
        if (! Schema::hasTable('security_audit')) {
            Schema::create('security_audit', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->string('action', 80);
                $t->foreignUuid('actor_id')->nullable()->constrained('users');
                $t->foreignUuid('target_user_id')->constrained('users');
                $t->timestamp('occurred_at', 6);
                $t->json('metadata_json');
                $t->index(['target_user_id', 'occurred_at']);
            });
        }
        if (! Schema::hasTable('ticket_sla')) {
            Schema::create('ticket_sla', function (Blueprint $t) {
                $t->foreignUuid('ticket_id')->primary()->constrained();
                $t->timestamp('created_at', 6);
                $t->timestamp('first_response_at', 6)->nullable();
                $t->unsignedInteger('cycle');
                $t->timestamp('cycle_started_at', 6);
                $t->timestamp('resolved_at', 6)->nullable();
                $t->timestamp('pending_started_at', 6)->nullable();
                $t->string('pending_resume_status', 20)->nullable();
                $t->text('pending_reason')->nullable();
            });
        }
        if (! Schema::hasTable('sla_cycles')) {
            Schema::create('sla_cycles', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->foreignUuid('ticket_id')->constrained();
                $t->unsignedInteger('cycle');
                $t->timestamp('started_at', 6);
                foreach (['first_response_at', 'resolved_at', 'ended_at'] as $field) {
                    $t->timestamp($field, 6)->nullable();
                }$t->string('end_status', 20)->nullable();
                $t->unique(['ticket_id', 'cycle']);
            });
        }
        if (! Schema::hasTable('sla_pauses')) {
            Schema::create('sla_pauses', function (Blueprint $t) {
                $t->uuid('id')->primary();
                $t->foreignUuid('ticket_id')->constrained();
                $t->unsignedInteger('cycle');
                $t->timestamp('started_at', 6);
                $t->timestamp('ended_at', 6)->nullable();
                $t->string('reason', 40);
                $t->index(['ticket_id', 'ended_at']);
            });
        }
        // Append-only MySQL guards are installed by the privileged setup helper; no SUPER grant to the application.
    }

    public function down(): void
    {
        foreach (['sla_pauses', 'sla_cycles', 'ticket_sla', 'security_audit', 'ticket_activity', 'attachments', 'comments', 'tickets', 'ticket_sequences', 'categories', 'team_members', 'teams', 'personal_access_tokens', 'users', 'role_permissions', 'permissions', 'roles'] as $table) {
            Schema::dropIfExists($table);
        }
    }
};
