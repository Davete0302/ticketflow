<?php

namespace App\Services;

use App\Models\Ticket;
use App\Models\User;
use App\Policies\TicketPolicy;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class NotificationService
{
    public function __construct(private TicketPolicy $policy) {}

    public function visible(User $user)
    {
        return DB::table('in_app_notifications as n')->where('n.recipient_id', $user->id)->where(function ($q) use ($user) {
            $q->where(fn ($q) => $q->where('n.visibility', 'public')->whereIn('n.ticket_id', $this->policy->scope(Ticket::query(), $user)->select('tickets.id')))
                ->orWhere(fn ($q) => $q->where('n.visibility', 'internal')->whereIn('n.ticket_id', $this->policy->scope(Ticket::query(), $user, true)->select('tickets.id')));
        });
    }

    public function notify(Ticket $ticket, string $kind, string $title, string $source, bool $staffOnly = false): void
    {
        $recipients = [];
        foreach (User::where('active', true)->where('must_change_password', false)->lazyById(100) as $user) {
            if (! ($staffOnly ? $this->policy->staff($user, $ticket) : $this->policy->view($user, $ticket))) {
                continue;
            }
            $added = DB::table('in_app_notifications')->insertOrIgnore(['id' => (string) Str::uuid(), 'recipient_id' => $user->id, 'ticket_id' => $ticket->id, 'kind' => $kind, 'title' => $title, 'visibility' => $staffOnly ? 'internal' : 'public', 'source_key' => hash('sha256', $source), 'created_at' => now()]);
            if ($added) {
                $recipients[] = $user->id;
            }
        }
        if ($recipients) {
            Realtime::notifications($recipients);
        }
    }

    public function flush(Ticket $ticket): void
    {
        $items = $ticket->getRelations()['pending_notifications'] ?? [];
        $ticket->unsetRelation('pending_notifications');
        foreach ($items as $item) {
            $action = $item['action'];
            $kind = match ($action) {
                'assigned' => 'ticket_assigned','reply_added' => 'public_reply','internal_note' => 'internal_note','reopened' => 'ticket_reopened','status_changed' => $ticket->status === 'resolved' ? 'ticket_resolved' : 'ticket_status_changed',default => null
            };
            if (! $kind) {
                continue;
            }
            $title = match ($kind) {
                'ticket_assigned' => 'Ticket assignment changed','public_reply' => 'New public reply','internal_note' => 'New internal note','ticket_reopened' => 'Ticket reopened','ticket_resolved' => 'Ticket resolved',default => 'Ticket status changed'
            };
            $this->notify($ticket, $kind, $title, 'activity:'.$item['id'], $item['visibility'] === 'internal');
        }
    }
}
