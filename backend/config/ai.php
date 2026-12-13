<?php

return [
    // Endpoints are deployment allowlists, not arbitrary URLs supplied by API callers.
    'ollama_url' => env('AI_OLLAMA_URL', 'http://127.0.0.1:11434'),
    'n8n_ollama_url' => env('AI_N8N_OLLAMA_URL', 'http://host.docker.internal:11434'),
    'cloud_url' => env('AI_CLOUD_URL', 'https://api.openai.com/v1'),
    'cloud_allowed_hosts' => array_filter(explode(',', env('AI_CLOUD_ALLOWED_HOSTS', 'api.openai.com'))),
    'n8n_url' => env('AI_N8N_URL', 'http://127.0.0.1:5689'),
];
