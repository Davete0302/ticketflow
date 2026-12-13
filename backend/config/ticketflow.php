<?php

return [
    'realtime_enabled' => (bool) env('REALTIME_ENABLED', false),
    'client_host' => env('REVERB_CLIENT_HOST', env('REVERB_HOST', '127.0.0.1')),
    'client_port' => (int) env('REVERB_CLIENT_PORT', env('REVERB_PORT', 8080)),
    'client_scheme' => env('REVERB_CLIENT_SCHEME', env('REVERB_SCHEME', 'http')),
];
