<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

class ActiveAccount
{
    public function handle(Request $request, Closure $next)
    {
        $user = $request->user();
        abort_unless($user && $user->active && $user->roleCode() !== 'automation', 401, 'Session expired.');
        if ($user->must_change_password && ! $request->is('api/v1/me', 'api/v1/password', 'api/v1/logout')) {
            abort(403, 'Change your password before continuing.');
        }

        return $next($request);
    }
}
