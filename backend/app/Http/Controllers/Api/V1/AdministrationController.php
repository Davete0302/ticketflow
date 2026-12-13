<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\Access;
use App\Services\Realtime;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

class AdministrationController extends Controller
{
    private function mutate(Request $r, callable $work)
    {
        return DB::transaction(function () use ($r, $work) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'settings.manage', true);

            return $work($actor);
        }, 3);
    }

    public function users(Request $r)
    {
        Access::require($r->user(), 'users.manage', true);
        $d = $r->validate(['search' => 'nullable|string|max:100']);
        $q = User::whereNotIn('role_id', DB::table('roles')->where('code', 'automation')->select('id'));
        if (! empty($d['search'])) {
            $q->where(fn ($q) => $q->where('name', 'like', '%'.$d['search'].'%')->orWhere('username', 'like', '%'.$d['search'].'%'));
        }$rows = $q->orderBy('name')->limit(1001)->get();
        abort_if($rows->count() > 1000, 422, 'Narrow the search.');

        $memberships = DB::table('team_members as m')->join('teams as t','t.id','=','m.team_id')->whereIn('m.user_id',$rows->pluck('id'))->orderBy('t.name')->get(['m.user_id','t.name'])->groupBy('user_id');
        foreach ($rows as $user) $user->setAttribute('team_names', ($memberships[$user->id] ?? collect())->pluck('name')->values()->all());
        return UserResource::collection($rows);
    }

    public function saveUser(Request $r, ?string $id = null)
    {
        $d = $r->validate(['name' => 'required|string|min:1|max:100', 'username' => 'required|string|regex:/^[a-z0-9][a-z0-9_.-]{2,39}$/', 'email' => 'nullable|email|max:255', 'role' => 'required|in:administrator,support_agent,employee,customer', 'active' => 'required|boolean', 'password' => ($id ? 'sometimes' : 'required').'|string|min:12|max:72']);

        return DB::transaction(function () use ($r, $d, $id) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'users.manage', true);
            $user = $id ? User::whereKey($id)->lockForUpdate()->firstOrFail() : new User;
            abort_if($id && $user->roleCode() === 'automation', 403);
            if (! $id || $user->roleCode() !== $d['role']) {
                Access::require($actor, 'roles.assign', true);
            }
            $email = isset($d['email']) ? mb_strtolower(trim($d['email'])) : null;
            abort_if(User::where('username', $d['username'])->when($id, fn ($q) => $q->whereKeyNot($id))->exists() || ($email && User::where('email', $email)->when($id, fn ($q) => $q->whereKeyNot($id))->exists()), 422, 'Duplicate account identifier.');
            if ($id && $user->roleCode() === 'administrator' && $user->active && (! $d['active'] || $d['role'] !== 'administrator')) {
                abort_if(User::where('role_id', $user->role_id)->where('active', true)->count() <= 1, 422, 'Cannot remove last active administrator.');
            }
            if ($id && (! $d['active'] || ! in_array($d['role'], ['administrator', 'support_agent'], true))) {
                abort_if(DB::table('tickets')->where('assignee_id', $id)->whereIn('status', ['open', 'in_progress', 'pending'])->exists(), 422, 'Reassign active tickets first.');
            }
            $old = $id ? $user->only(['role_id', 'active']) : [];
            $user->fill(['name' => trim($d['name']), 'username' => $d['username'], 'email' => $email, 'role_id' => DB::table('roles')->where('code', $d['role'])->value('id'), 'active' => $d['active']]);
            if (! $id) {
                abort_if(strlen($d['password']) > 72, 422);
                $user->password_hash = Hash::make($d['password']);
                $user->must_change_password = true;
            } $user->save();
            if ($id && (! $user->active || $old['role_id'] !== $user->role_id)) {
                Realtime::revoking($user);
                $user->tokens()->delete();
            }Access::audit($actor, $id ? 'user_updated' : 'user_created', $user->id, ['old' => $old, 'new' => $user->only(['role_id', 'active'])]);

            return new UserResource($user);
        }, 3);
    }

    public function resetPassword(Request $r, string $id)
    {
        $d = $r->validate(['password' => 'required|string|min:12|max:72']);
        abort_if(strlen($d['password']) > 72, 422);

        return DB::transaction(function () use ($r, $d, $id) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            Access::require($actor, 'users.manage', true);
            abort_if($actor->id === $id, 422);
            $user = User::whereKey($id)->lockForUpdate()->firstOrFail();
            abort_if($user->roleCode() === 'automation', 403);
            $user->update(['password_hash' => Hash::make($d['password']), 'must_change_password' => true]);
            Realtime::revoking($user);
            $user->tokens()->delete();
            Access::audit($actor, 'password_reset', $id);

            return response()->noContent();
        });
    }

    public function index(Request $r)
    {
        Access::require($r->user(), 'settings.manage', true);
        $teams = DB::table('teams')->orderBy('name')->limit(201)->get();
        $categories = DB::table('categories')->orderBy('name')->limit(501)->get();
        abort_if($teams->count() > 200 || $categories->count() > 500, 422);
        $members = DB::table('team_members')->whereIn('team_id', $teams->pluck('id'))->get()->groupBy('team_id');
        foreach ($teams as $team) {
            $team->members = ($members[$team->id] ?? collect())->pluck('user_id')->values();
        }$staff = DB::table('users')->join('roles', 'roles.id', '=', 'users.role_id')->where('users.active', true)->whereIn('roles.code', ['administrator', 'support_agent'])->orderBy('users.name')->limit(1001)->get(['users.id', 'users.name', 'roles.code as role']);
        abort_if($staff->count() > 1000, 422);

        return ['teams' => $teams, 'categories' => $categories, 'staff' => $staff];
    }

    public function category(Request $r, ?string $id = null)
    {
        $d = $r->validate(['name' => 'required|string|min:1|max:80', 'type' => 'required|in:internal_it,customer_support,both', 'active' => 'required|boolean', 'default_team_id' => 'nullable|uuid']);

        return $this->mutate($r, function ($actor) use ($d, $id) {
            $old = $id ? DB::table('categories')->where('id', $id)->lockForUpdate()->firstOrFail() : null;
            $name = trim($d['name']);
            abort_if(DB::table('categories')->whereRaw('LOWER(TRIM(name))=?', [mb_strtolower($name)])->where('ticket_type', $d['type'])->when($id, fn ($q) => $q->where('id', '!=', $id))->exists(), 422, 'Duplicate category.');
            if ($id && $d['type'] !== 'both') {
                abort_if(DB::table('tickets')->where('category_id', $id)->where('type', '!=', $d['type'])->exists(), 422, 'Existing tickets require this category type.');
            }if (! empty($d['default_team_id'])) {
                abort_unless(DB::table('teams')->where('id', $d['default_team_id'])->where('active', true)->lockForUpdate()->exists(), 422);
            }$key = $id ?? (string) Str::uuid();
            $values = ['name' => $name, 'ticket_type' => $d['type'], 'active' => $d['active'], 'default_team_id' => $d['default_team_id'] ?? null, 'updated_at' => now()];
            if ($id) {
                DB::table('categories')->where('id', $id)->update($values);
            } else {
                DB::table('categories')->insert(['id' => $key, ...$values, 'created_at' => now()]);
            }Access::audit($actor, $id ? 'category_updated' : 'category_created', $actor->id, ['category_id' => $key, 'old' => $old, 'new' => $values]);

            return ['id' => $key];
        });
    }

    public function team(Request $r, ?string $id = null)
    {
        $d = $r->validate(['name' => 'required|string|min:1|max:80', 'active' => 'required|boolean', 'members' => 'required|array|max:1000', 'members.*' => 'required|uuid|distinct']);

        return $this->mutate($r, function ($actor) use ($d, $id) {
            Access::require($actor, 'users.manage', true);
            $old = $id ? DB::table('teams')->where('id', $id)->lockForUpdate()->firstOrFail() : null;
            $name = trim($d['name']);
            abort_if(DB::table('teams')->whereRaw('LOWER(TRIM(name))=?', [mb_strtolower($name)])->when($id, fn ($q) => $q->where('id', '!=', $id))->exists(), 422);
            $previous = $id ? DB::table('team_members')->where('team_id', $id)->pluck('user_id')->all() : [];
            $active = DB::table('tickets')->where('team_id', $id)->whereIn('status', ['open', 'in_progress', 'pending']);
            if ($id && ! $d['active']) {
                abort_if((clone $active)->exists(), 422, 'Re-route active tickets first.');
            }if ($id && $d['active'] && ! $d['members']) {
                abort_if((clone $active)->whereNull('assignee_id')->exists(), 422);
            }
            foreach (array_diff($d['members'], $previous) as $member) {
                $user = User::whereKey($member)->lockForUpdate()->firstOrFail();
                abort_unless($user->active && $user->staff(), 422);
            }
            foreach (array_diff($previous, $d['members']) as $member) {
                abort_if((clone $active)->where('assignee_id', $member)->exists(), 422, 'Reassign active tickets first.');
            }
            $key = $id ?? (string) Str::uuid();
            $values = ['name' => $name, 'active' => $d['active'], 'updated_at' => now()];
            if ($id) {
                DB::table('teams')->where('id', $id)->update($values);
            } else {
                DB::table('teams')->insert(['id' => $key, ...$values, 'created_at' => now()]);
            }
            foreach (array_diff($previous, $d['members']) as $member) {
                DB::table('team_members')->where('team_id', $key)->where('user_id', $member)->delete();
                Access::audit($actor, 'team_member_removed', $member, ['team_id' => $key]);
            }
            foreach (array_diff($d['members'], $previous) as $member) {
                DB::table('team_members')->insert(['team_id' => $key, 'user_id' => $member]);
                Access::audit($actor, 'team_member_added', $member, ['team_id' => $key]);
            }
            $cleared = 0;
            if (! $d['active']) {
                $cleared = DB::table('categories')->where('default_team_id', $key)->update(['default_team_id' => null, 'updated_at' => now()]);
            }Access::audit($actor, $id ? 'team_updated' : 'team_created', $actor->id, ['team_id' => $key, 'old' => $old, 'new' => $values, 'defaults_cleared' => $cleared]);

            return ['id' => $key];
        });
    }
}
