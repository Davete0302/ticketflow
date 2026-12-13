<?php

use App\Models\User;
use Illuminate\Support\Facades\Broadcast;

Broadcast::channel('users.{id}.{tokenId}', function (User $user, string $id, string $tokenId) {
    return $user->id === $id && $user->active && ! $user->must_change_password && (string) $user->currentAccessToken()?->getKey() === $tokenId;
}, ['guards' => ['sanctum']]);
