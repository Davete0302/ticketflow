<?php

namespace App\Policies;

use App\Models\Ticket;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

class TicketPolicy
{
    public function scope(Builder $query, User $user, bool $staffOnly = false): Builder
    {
        $grants = $user->permissions();
        $role = $user->roleCode();

        return $query->where(function ($q) use ($user, $grants, $role, $staffOnly) {
            $q->whereRaw('0=1');
            if ($role === 'automation' && in_array('tickets.assign', $grants, true)) {
                $q->orWhere(fn ($s) => $s->whereNull('assignee_id')->whereNull('team_id')->whereIn('status', ['open', 'in_progress', 'pending'])->whereNotExists(fn ($a) => $a->selectRaw('1')->from('ticket_activity')->whereColumn('ticket_activity.ticket_id', 'tickets.id')->where('action', 'assigned')));
            }
            if ($role === 'administrator' && in_array('tickets.view_all', $grants, true)) {
                $q->orWhereRaw('1=1');
            }
            if ($role === 'support_agent' && in_array('tickets.view_authorized', $grants, true)) {
                $q->orWhere(function ($q) use ($user) {
                    $q->where('assignee_id', $user->id)->orWhereIn('team_id', DB::table('team_members')->join('teams', 'teams.id', '=', 'team_members.team_id')->where('user_id', $user->id)->where('teams.active', true)->select('team_id'));
                });
            }
            if (! $staffOnly && in_array('tickets.view_own', $grants, true)) {
                $q->orWhere(function ($q) use ($user, $role) {
                    $q->where('requester_id', $user->id);
                    if ($role === 'employee') {
                        $q->where('type', 'internal_it');
                    }if ($role === 'customer') {
                        $q->where('type', 'customer_support');
                    }
                });
            }
        });
    }

    public function view(User $user, Ticket $ticket): bool
    {
        return $user->active && $this->scope(Ticket::query(), $user)->whereKey($ticket->id)->exists();
    }

    public function staff(User $user, Ticket $ticket): bool
    {
        return $this->scope(Ticket::query(), $user, true)->whereKey($ticket->id)->exists();
    }

    public function staffAction(User $user, Ticket $ticket, string $permission): void
    {
        abort_unless($this->staff($user, $ticket) && $user->canDo($permission), 403, 'Action not permitted.');
    }
}
