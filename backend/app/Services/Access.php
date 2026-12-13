<?php

namespace App\Services;

use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class Access
{
    const ROLES = ['administrator', 'support_agent', 'employee', 'customer'];

    const PERMISSIONS = ['users.manage', 'roles.assign', 'settings.manage', 'tickets.view_all', 'tickets.view_authorized', 'tickets.assign', 'tickets.respond', 'tickets.update_status', 'tickets.resolve', 'tickets.create_internal', 'tickets.create_customer', 'tickets.view_own', 'tickets.reply_own', 'profile.edit', 'tickets.create_on_behalf', 'tickets.edit', 'tickets.change_priority', 'tickets.change_category', 'tickets.internal_notes', 'kb.read', 'kb.write', 'kb.manage', 'ai.use'];

    public static function defaults(string $role): array
    {
        return match ($role) {
            'administrator' => self::PERMISSIONS,'support_agent' => ['tickets.create_on_behalf', 'tickets.edit', 'tickets.change_priority', 'tickets.change_category', 'tickets.internal_notes', 'tickets.view_authorized', 'tickets.assign', 'tickets.respond', 'tickets.update_status', 'tickets.resolve', 'tickets.create_internal', 'tickets.view_own', 'tickets.reply_own', 'profile.edit', 'ai.use', 'kb.read', 'kb.write'],'employee' => ['tickets.create_internal', 'tickets.view_own', 'tickets.reply_own', 'profile.edit', 'ai.use', 'kb.read'],'customer' => ['tickets.create_customer', 'tickets.view_own', 'tickets.reply_own', 'profile.edit', 'ai.use', 'kb.read']
        };
    }

    public static function require(User $user, string $permission, bool $admin = false): void
    {
        abort_unless($user->active && (! $admin || $user->roleCode() === 'administrator') && $user->canDo($permission), 403, 'Action not permitted.');
    }

    public static function actor(User $user): User
    {
        $fresh = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
        abort_unless($fresh->active && ! $fresh->must_change_password, 403, 'Account unavailable or password change required.');

        return $fresh;
    }

    public static function audit(?User $actor, string $action, string $target, array $metadata = []): void
    {
        DB::table('security_audit')->insert(['id' => (string) Str::uuid(), 'actor_id' => $actor?->id, 'target_user_id' => $target, 'action' => $action, 'occurred_at' => now(), 'metadata_json' => json_encode($metadata, JSON_THROW_ON_ERROR)]);
        Realtime::administration($action, $target);
    }

    public static function adminLock(): void
    {
        DB::table('ticket_sequences')->where('scope', 'administration')->lockForUpdate()->firstOrFail();
    }
}
