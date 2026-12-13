<?php

namespace App\Services\AI;

use Illuminate\Support\Facades\DB;

class Settings
{
    public static function get(): array
    {
        $r = DB::table('ai_settings')->where('id', 1)->first();

        return ['auto_analyze' => false, 'cloud_daily_requests' => 5, 'cloud_daily_budget' => 1, 'input_price_per_million' => 0, 'output_price_per_million' => 0, 'version' => (int) $r->version, ...json_decode($r->configuration, true)];
    }

    public static function providerUrl(string $provider, bool $container = false): string
    {
        if ($provider === 'ollama') {
            $url = rtrim(config($container ? 'ai.n8n_ollama_url' : 'ai.ollama_url'), '/');
            $p = parse_url($url);
            abort_unless(in_array($p['scheme'] ?? '', ['http', 'https']) && in_array($p['host'] ?? '', ['127.0.0.1', 'localhost', 'host.docker.internal']) && ! isset($p['user']) && ! isset($p['pass']) && empty($p['query']) && empty($p['fragment']), 422);

            return $url;
        }
        $url = rtrim(config('ai.cloud_url'), '/');
        $p = parse_url($url);
        abort_unless(($p['scheme'] ?? '') === 'https' && in_array($p['host'] ?? '', config('ai.cloud_allowed_hosts'), true) && ! isset($p['user']) && ! isset($p['pass']) && empty($p['query']) && empty($p['fragment']) && (! isset($p['port']) || $p['port'] === 443), 422);

        return $url;
    }
}
