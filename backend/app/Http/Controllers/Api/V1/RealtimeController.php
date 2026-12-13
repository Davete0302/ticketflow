<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;

class RealtimeController extends Controller
{
    public function config(Request $request)
    {
        return response()->json([
            'channel' => 'users.'.$request->user()->id.'.'.$request->user()->currentAccessToken()?->getKey(),
            'enabled' => (bool) config('ticketflow.realtime_enabled') && config('broadcasting.default') === 'reverb',
            'broadcaster' => config('broadcasting.default'),
            'key' => config('broadcasting.connections.reverb.key'),
            'host' => config('ticketflow.client_host'),
            'port' => config('ticketflow.client_port'),
            'scheme' => config('ticketflow.client_scheme'),
        ])->header('Cache-Control', 'no-store');
    }
}
