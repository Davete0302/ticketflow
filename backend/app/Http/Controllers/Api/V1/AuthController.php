<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\AuthRequest;
use App\Http\Resources\UserResource;
use App\Models\User;
use App\Services\Access;
use App\Services\Realtime;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    private function snapshot(User $user): array
    {
        return ['user' => (new UserResource($user))->resolve(), 'permissions' => $user->permissions(), 'team_ids' => DB::table('team_members')->join('teams', 'teams.id', '=', 'team_members.team_id')->where('user_id', $user->id)->where('teams.active', true)->orderBy('team_id')->pluck('team_id')];
    }

    public function login(AuthRequest $request)
    {
        $data = $request->validated();

        return DB::transaction(function () use ($data) {
            $user = User::where(function ($q) use ($data) {
                $q->where('username', $data['identity'])->orWhere('email', $data['identity']);
            })->lockForUpdate()->first();
            // A fixed valid bcrypt dummy avoids skipping hashing for unknown accounts.
            if ($user && $user->roleCode() === 'automation') {
                $user = null;
            }
            $hash = $user?->password_hash ?? '$2y$12$w8E7pAw9tf5MZ2PIU8pjju1f8xYRzvVvUqUUKI3ikC45aM1ZqaB2u';
            $valid = Hash::check($data['password'], $hash);
            if (! $user || ! $user->active || ! $valid) {
                throw ValidationException::withMessages(['identity' => 'Unable to sign in with those credentials.']);
            }
            $user->update(['last_login_at' => now()]);
            Access::audit($user, 'login', $user->id);
            $token = $user->createToken('TicketFlow desktop/mobile', ['*'], now()->addHours(8));

            return [...$this->snapshot($user), 'token' => $token->plainTextToken];
        });
    }

    public function me(Request $request)
    {
        return $this->snapshot($request->user());
    }

    public function logout(Request $request)
    {
        DB::transaction(function () use ($request) {
            $user = User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
            Access::audit($user, 'logout', $user->id);
            Realtime::revoking($user, only: $request->user()->currentAccessToken()?->getKey());
            $request->user()->currentAccessToken()?->delete();
        });

        return response()->noContent();
    }

    public function profile(AuthRequest $request)
    {
        $data = $request->validated();
        $user = DB::transaction(function () use ($request, $data) {
            $user = Access::actor($request->user());
            Access::require($user, 'profile.edit');
            $email = isset($data['email']) ? mb_strtolower(trim($data['email'])) : null;
            abort_if($email && User::where('email', $email)->whereKeyNot($user->id)->exists(), 422, 'Email is already in use.');
            $user->update(['name' => trim($data['name']), 'email' => $email]);
            Access::audit($user, 'profile_updated', $user->id);

            return $user;
        });

        return $this->snapshot($user);
    }

    public function password(AuthRequest $request)
    {
        $data = $request->validated();
        abort_if(strlen($data['password']) > 72, 422, 'Password exceeds 72 bytes.');
        $user = DB::transaction(function () use ($request, $data) {
            $user = User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
            abort_unless($user->active && Hash::check($data['current'], $user->password_hash), 422, 'Current password is incorrect.');
            $user->update(['password_hash' => Hash::make($data['password']), 'must_change_password' => false]);
            $current = $request->user()->currentAccessToken();
            Realtime::revoking($user, except: $current?->getKey());
            $user->tokens()->when($current, fn ($q) => $q->where('id', '!=', $current->id))->delete();
            Access::audit($user, 'password_changed', $user->id);

            return $user;
        });

        return $this->snapshot($user);
    }
}
