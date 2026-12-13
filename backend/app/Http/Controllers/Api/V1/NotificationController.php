<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\NotificationService;
use App\Services\Realtime;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class NotificationController extends Controller
{
    public function __construct(private NotificationService $service) {}

    public function index(Request $r)
    {
        $d = $r->validate(['page' => 'nullable|integer|min:0|max:100000', 'unread' => 'nullable|boolean']);
        $q = $this->service->visible($r->user());
        if ($d['unread'] ?? false) {
            $q->whereNull('n.read_at');
        }$count = (clone $q)->count();
        $rows = $q->join('tickets as nt', 'nt.id', '=', 'n.ticket_id')->orderByDesc('n.created_at')->orderByDesc('n.id')->offset(($d['page'] ?? 0) * 25)->limit(25)->get(['n.id', 'n.ticket_id', 'n.kind', 'n.title', 'n.read_at', 'n.created_at', 'nt.reference as ticket_reference', 'nt.title as ticket_title']);

        return ['notifications' => $rows->map(function ($row) {
            $row->created_at = CarbonImmutable::parse($row->created_at, 'UTC')->toISOString();
            $row->read_at = $row->read_at ? CarbonImmutable::parse($row->read_at, 'UTC')->toISOString() : null;

            return $row;
        }), 'total' => $count];
    }

    public function count(Request $r)
    {
        return ['unread' => $this->service->visible($r->user())->whereNull('n.read_at')->count()];
    }

    public function read(Request $r, string $id)
    {
        return DB::transaction(function () use ($r, $id) {
            $row = $this->service->visible($r->user())->where('n.id', $id)->firstOrFail();
            DB::table('in_app_notifications')->where('id', $row->id)->whereNull('read_at')->update(['read_at' => now()]);
            Realtime::notifications([$r->user()->id]);

            return response()->noContent();
        });
    }

    public function all(Request $r)
    {
        return DB::transaction(function () use ($r) {
            $this->service->visible($r->user())->whereNull('n.read_at')->select('n.id')->chunkById(250, function ($rows) {
                DB::table('in_app_notifications')->whereIn('id', $rows->pluck('id'))->update(['read_at' => now()]);
            }, 'n.id', 'id');
            Realtime::notifications([$r->user()->id]);

            return response()->noContent();
        });
    }
}
