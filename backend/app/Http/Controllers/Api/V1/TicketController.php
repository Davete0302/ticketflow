<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\TicketRequest;
use App\Http\Resources\TicketResource;
use App\Models\Ticket;
use App\Services\TicketService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class TicketController extends Controller
{
    public function __construct(private TicketService $service) {}

    public function index(Request $r)
    {
        $d = $r->validate(['search' => 'nullable|string|max:200', 'page' => 'nullable|integer|min:0|max:100000', 'status' => 'nullable|in:open,in_progress,pending,resolved,closed,cancelled', 'priority' => 'nullable|in:low,medium,high,critical', 'category_id' => 'nullable|uuid', 'type' => 'nullable|in:internal_it,customer_support', 'assignee_id' => 'nullable|uuid', 'view' => 'nullable|in:all,mine,assigned', 'sort' => 'nullable|in:updated,created,priority']);
        $q = $this->service->policy->scope(Ticket::query(), $r->user());
        foreach (['status', 'priority', 'category_id', 'type', 'assignee_id'] as $field) {
            if (isset($d[$field])) {
                $q->where($field, $d[$field]);
            }
        }if (($d['view'] ?? '') === 'mine') {
            $q->where('requester_id', $r->user()->id);
        }if (($d['view'] ?? '') === 'assigned') {
            $q->where('assignee_id', $r->user()->id);
        }
        if (! empty($d['search'])) {
            $term = '%'.str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], $d['search']).'%';
            $q->where(fn ($q) => $q->where('reference', 'like', $term)->orWhere('title', 'like', $term));
        }
        $total = (clone $q)->count();
        if (($d['sort'] ?? '') === 'priority') {
            $q->orderByRaw("CASE priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 WHEN 'medium' THEN 2 ELSE 3 END");
        } else {
            $q->orderByDesc(($d['sort'] ?? 'updated') === 'created' ? 'created_at' : 'updated_at');
        }

        return ['tickets' => TicketResource::collection($q->orderBy('id')->offset(($d['page'] ?? 0) * 25)->limit(25)->get())->resolve(), 'total' => $total];
    }

    public function show(Request $r, string $id)
    {
        $ticket = $this->service->visible($r->user(), $id);
        $staff = $this->service->policy->staff($r->user(), $ticket);
        $comments = DB::table('comments')->join('users', 'users.id', '=', 'comments.author_id')->where('ticket_id', $id)->when(! $staff, fn ($q) => $q->where('visibility', 'public'))->orderBy('comments.created_at')->orderBy('comments.id')->limit(500)->get(['comments.*', 'users.name as author_name']);
        $activity = DB::table('ticket_activity')->leftJoin('users', 'users.id', '=', 'ticket_activity.actor_id')->where('ticket_id', $id)->when(! $staff, fn ($q) => $q->where('visibility', 'public'))->orderBy('occurred_at')->orderBy('ticket_activity.id')->limit(500)->get(['ticket_activity.id', 'description', 'visibility', 'occurred_at', 'users.name as actor_name']);
        $files = DB::table('attachments')->where('ticket_id', $id)->where('state', 'ready')->when(! $staff, fn ($q) => $q->where('visibility', 'public'))->limit(500)->get(['id', 'original_name', 'visibility', 'mime_type', 'byte_size', 'comment_id']);

        return ['ticket' => (new TicketResource($ticket))->resolve(), 'comments' => TicketService::rows($comments), 'activity' => TicketService::rows($activity), 'attachments' => $files, 'staff' => $staff, 'pending_resume_status' => DB::table('ticket_sla')->where('ticket_id', $id)->value('pending_resume_status')];
    }

    public function store(TicketRequest $r)
    {
        return (new TicketResource($this->service->create($r->user(), $r->validated())))->response()->setStatusCode(201);
    }

    public function update(TicketRequest $r, string $id)
    {
        return new TicketResource($this->service->edit($r->user(), $id, $r->validated()));
    }

    public function assign(TicketRequest $r, string $id)
    {
        return new TicketResource($this->service->assign($r->user(), $id, $r->validated()));
    }

    public function transition(TicketRequest $r, string $id)
    {
        return new TicketResource($this->service->transition($r->user(), $id, $r->validated()));
    }

    public function reply(TicketRequest $r, string $id)
    {
        $ticket = $this->service->reply($r->user(), $id, $r->validated());
        $comment = $ticket->getRelation('reply_result')->id;
        $ticket->unsetRelation('reply_result');

        return ['comment_id' => $comment, 'ticket' => (new TicketResource($ticket))->resolve()];
    }

    public function activity(Request $r, string $id)
    {
        return $this->show($r, $id)['activity'];
    }

    public function options(Request $r)
    {
        $user = $r->user();
        $staff = $user->staff();
        $role = $user->roleCode();
        $categories = DB::table('categories')->where('active', true)->when(! $staff, fn ($q) => $q->whereIn('ticket_type', [$role === 'customer' ? 'customer_support' : 'internal_it', 'both']))->orderBy('name')->limit(501)->get();
        abort_if($categories->count() > 500, 422, 'Too many categories.');
        $people = $staff ? DB::table('users')->join('roles', 'roles.id', '=', 'users.role_id')->where('users.active', true)->orderBy('users.name')->limit(1001)->get(['users.id', 'users.name', 'roles.code as role']) : collect();
        abort_if($people->count() > 1000, 422);
        $eligible = $people->whereIn('role', ['administrator', 'support_agent'])->values();
        $teams = $staff ? DB::table('teams')->where('active', true)->when($role !== 'administrator', fn ($q) => $q->whereIn('id', DB::table('team_members')->where('user_id', $user->id)->select('team_id')))->limit(201)->get(['id', 'name']) : collect();
        abort_if($teams->count() > 200, 422);
        $members = DB::table('team_members')->whereIn('team_id', $teams->pluck('id'))->get()->groupBy('team_id')->map(fn ($rows) => $rows->pluck('user_id')->values());

        return ['categories' => $categories, 'people' => $people, 'staff' => $eligible, 'teams' => $teams, 'members' => (object) $members->all()];
    }
}
