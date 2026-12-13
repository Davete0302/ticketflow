<?php

namespace App\Http\Resources;

use Illuminate\Http\Resources\Json\JsonResource;

class UserResource extends JsonResource
{
    public function toArray($request): array
    {
        return ['team_names' => $this->getAttribute('team_names') ?? [], 'id' => $this->id, 'username' => $this->username, 'name' => $this->name, 'email' => $this->email, 'role_id' => $this->role_id, 'role_code' => $this->roleCode(), 'active' => (bool) $this->active, 'must_change_password' => (bool) $this->must_change_password, 'last_login_at' => $this->last_login_at?->toISOString(), 'created_at' => $this->created_at->toISOString(), 'updated_at' => $this->updated_at->toISOString()];
    }
}
