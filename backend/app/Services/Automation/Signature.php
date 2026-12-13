<?php

namespace App\Services\Automation;

use Illuminate\Support\Str;

class Signature
{
    public static function digest(string $method, string $path, string $timestamp, string $nonce, string $body, string $secret): string
    {
        return hash_hmac('sha256', strtoupper($method)."\n".$path."\n".$timestamp."\n".$nonce."\n".hash('sha256', $body), $secret);
    }

    public static function headers(string $method, string $path, string $body): array
    {
        $ts = (string) now()->timestamp;
        $nonce = (string) Str::uuid();

        return ['X-TF-Key' => config('automation.key_id'), 'X-TF-Time' => $ts, 'X-TF-Nonce' => $nonce, 'X-TF-Signature' => self::digest($method, $path, $ts, $nonce, $body, config('automation.secret'))];
    }

    public static function ready(): bool
    {
        return strlen(config('automation.secret')) >= 32 && preg_match('/^[a-zA-Z0-9_-]{1,40}$/', config('automation.key_id'));
    }
}
