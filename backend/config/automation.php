<?php

return [
    'key_id' => env('AUTOMATION_KEY_ID', 'ticketflow-v1'),
    'secret' => env('AUTOMATION_SIGNING_SECRET', ''),
    'previous_key_id' => env('AUTOMATION_PREVIOUS_KEY_ID', ''),
    'previous_secret' => env('AUTOMATION_PREVIOUS_SIGNING_SECRET', ''),
    'n8n_url' => env('AUTOMATION_N8N_URL', 'http://127.0.0.1:5689'),
];
