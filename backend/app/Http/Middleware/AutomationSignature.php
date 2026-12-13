<?php

namespace App\Http\Middleware;

use App\Services\AI\Settings;
use App\Services\Automation\Signature;
use Closure;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AutomationSignature
{
    public function handle(Request $r, Closure $next, string $mode = 'automation')
    {
        abort_unless(Signature::ready(), 503);
        abort_if(strlen($r->getContent()) > 65536, 413);
        $id = (string) $r->header('X-TF-Key');
        $ts = (string) $r->header('X-TF-Time');
        $nonce = (string) $r->header('X-TF-Nonce');
        $sig = (string) $r->header('X-TF-Signature');
        $secret = $id === config('automation.key_id') ? config('automation.secret') : ($id === config('automation.previous_key_id') ? config('automation.previous_secret') : '');
        abort_unless(strlen($secret) >= 32 && ctype_digit($ts) && abs(now()->timestamp - (int) $ts) <= 300 && strlen($nonce) <= 64 && preg_match('/^[a-zA-Z0-9-]{16,64}$/', $nonce) && preg_match('/^[a-f0-9]{64}$/', $sig), 401);
        abort_unless(hash_equals(Signature::digest($r->method(), '/'.$r->path(), $ts, $nonce, $r->getContent(), $secret), $sig), 401);
        abort_unless(DB::table('automation_nonces')->insertOrIgnore(['id' => hash('sha256', $id.':'.$nonce), 'expires_at' => now()->addMinutes(11)]), 409);
        if ($mode === 'test') return $next($r);
        if ($r->path() === 'api/v1/automation/integration/log' && Settings::get()['enabled']) {
            return $next($r);
        }
        abort_unless($mode === 'ai' ? Settings::get()['enabled'] : DB::table('automation_settings')->where('id', 1)->value('enabled'), 503);

        return $next($r);
    }
}
