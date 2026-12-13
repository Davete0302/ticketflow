<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    public function newUniqueId(): string
    {
        return (string) \Illuminate\Support\Str::uuid();
    }
    use HasApiTokens,HasUuids;

    protected $guarded = [];

    protected $hidden = ['password_hash'];

    protected function casts(): array
    {
        return ['active' => 'boolean', 'must_change_password' => 'boolean', 'last_login_at' => 'datetime'];
    }

    public function getAuthPasswordName()
    {
        return 'password_hash';
    }

    public function roleCode(): string
    {
        return DB::table('roles')->where('id', $this->role_id)->value('code');
    }

    public function permissions(): array
    {
        return DB::table('permissions')->join('role_permissions', 'permissions.id', '=', 'role_permissions.permission_id')->where('role_id', $this->role_id)->pluck('code')->all();
    }

    public function canDo(string $permission): bool
    {
        return $this->active && in_array($permission, $this->permissions(), true);
    }

    public function staff(): bool
    {
        return in_array($this->roleCode(), ['administrator', 'support_agent'], true);
    }
}
