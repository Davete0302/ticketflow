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
        Schema::create('kb_categories', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('name', 80)->unique();
            $t->boolean('active');
            $t->timestamps(6);
        });
        Schema::create('kb_articles', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->string('title', 200);
            $t->string('slug', 220)->unique();
            $t->string('summary', 1000);
            $t->text('body');
            $t->foreignUuid('category_id')->constrained('kb_categories');
            $t->string('visibility', 10);
            $t->string('status', 12);
            $t->foreignUuid('author_id')->constrained('users');
            $t->foreignUuid('editor_id')->constrained('users');
            $t->unsignedInteger('version');
            $t->timestamp('published_at', 6)->nullable();
            $t->timestamps(6);
            $t->index(['status', 'visibility', 'updated_at', 'id']);
            $t->index(['category_id', 'status']);
            $t->index(['author_id', 'updated_at']);
        });
        Schema::create('kb_revisions', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('article_id')->constrained('kb_articles');
            $t->unsignedInteger('version');
            $t->foreignUuid('editor_id')->constrained('users');
            $t->json('snapshot');
            $t->timestamp('created_at', 6);
            $t->unique(['article_id', 'version']);
        });
        Schema::create('kb_feedback', function (Blueprint $t) {
            $t->uuid('id')->primary();
            $t->foreignUuid('article_id')->constrained('kb_articles');
            $t->foreignUuid('user_id')->constrained('users');
            $t->boolean('helpful');
            $t->timestamps(6);
            $t->unique(['article_id', 'user_id']);
        });
        foreach (['kb.read', 'kb.write', 'kb.manage'] as $code) {
            $id = (string) Str::uuid();
            DB::table('permissions')->insert(['id' => $id, 'code' => $code, 'description' => $code, 'created_at' => now(), 'updated_at' => now()]);
            foreach (DB::table('roles')->get() as $role) {
                if ($code === 'kb.read' || ($code === 'kb.write' && in_array($role->code, ['administrator', 'support_agent'])) || ($code === 'kb.manage' && $role->code === 'administrator')) {
                    DB::table('role_permissions')->insert(['role_id' => $role->id, 'permission_id' => $id]);
                }
            }
        }
        DB::table('kb_categories')->insert(['id' => (string) Str::uuid(), 'name' => 'General help', 'active' => true, 'created_at' => now(), 'updated_at' => now()]);
    }

    public function down(): void
    {
        foreach (['kb_feedback', 'kb_revisions', 'kb_articles', 'kb_categories'] as $table) {
            Schema::dropIfExists($table);
        }$ids = DB::table('permissions')->whereIn('code', ['kb.read', 'kb.write', 'kb.manage'])->pluck('id');
        DB::table('role_permissions')->whereIn('permission_id', $ids)->delete();
        DB::table('permissions')->whereIn('id',$ids)->delete();
    }
};
