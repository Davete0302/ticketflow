<?php

namespace App\Services;

use App\Models\Ticket;
use App\Models\User;
use App\Policies\TicketPolicy;
use App\Services\Automation\Integration;
use App\Services\Automation\Outbox;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class TicketService
{
    public function __construct(public TicketPolicy $policy) {}

    public function visible(User $actor, string $id, bool $lock = false): Ticket
    {
        $query = $this->policy->scope(Ticket::query(), $actor)->whereKey($id);

        return ($lock ? $query->lockForUpdate() : $query)->firstOrFail();
    }

    public function activity(Ticket $ticket, User $actor, string $action, string $description, string $visibility = 'public', array $old = [], array $new = []): void
    {
        $activityId = (string) Str::uuid();
        DB::table('ticket_activity')->insert(['id' => $activityId, 'ticket_id' => $ticket->id, 'actor_id' => $actor->id, 'actor_kind' => 'user', 'action' => $action, 'description' => $description, 'visibility' => $visibility, 'occurred_at' => now(), 'old_values_json' => json_encode($old), 'new_values_json' => json_encode($new)]);
        $pending = $ticket->getRelations()['pending_notifications'] ?? [];
        $pending[] = ['id' => $activityId, 'action' => $action, 'visibility' => $visibility];
        $ticket->setRelation('pending_notifications', $pending);
        Realtime::ticket($ticket->id, $visibility === 'internal');
    }

    public function active(Ticket $ticket): void
    {
        abort_if(in_array($ticket->status, ['resolved', 'closed', 'cancelled'], true), 422, 'Reopen this ticket before editing.');
    }

    public function write(User $actor, string $id, int $version, callable $action): Ticket
    {
        return DB::transaction(function () use ($actor, $id, $version, $action) {
            $actor = Access::actor($actor);
            $ticket = $this->visible($actor, $id, true);
            abort_unless($ticket->version === $version, 409);
            $beforeAutomation = $ticket->only(['priority', 'status', 'assignee_id', 'team_id']);
            $previousCycle = DB::table('ticket_sla')->where('ticket_id', $id)->value('cycle');
            app(SlaEngine::class)->sync($ticket, false);
            $action($actor, $ticket);
            $ticket->version++;
            $ticket->save();
            if (DB::table('ticket_sla')->where('ticket_id', $id)->value('cycle') !== $previousCycle) {
                app(SlaEngine::class)->start($ticket);
            }
            app(SlaEngine::class)->sync($ticket);
            app(NotificationService::class)->flush($ticket);
            if (array_key_exists('team_id', $ticket->getChanges()) || array_key_exists('assignee_id', $ticket->getChanges())) {
                Realtime::administration('team_visibility_changed', $actor->id);
            }

            if (isset($beforeAutomation)) {
                foreach (['priority' => 'priority_changed', 'status' => 'status_changed', 'assignee_id' => 'assigned', 'team_id' => 'assigned'] as $field => $kind) {
                    if ($beforeAutomation[$field] !== $ticket->$field) {
                        Outbox::record('ticket.'.$kind, $ticket, $ticket->id.':'.$ticket->version.':'.$kind);
                    }
                }
                if ($beforeAutomation['status'] !== $ticket->status && ($ticket->status === 'resolved' || ($ticket->status === 'open' && in_array($beforeAutomation['status'], ['resolved', 'closed', 'cancelled'])))) {
                    Outbox::record('ticket.'.($ticket->status === 'resolved' ? 'resolved' : 'reopened'), $ticket, $ticket->id.':'.$ticket->version.':lifecycle');
                }
            }

            return $ticket;
        }, 3);
    }

    private function category(string $id, string $type): object
    {
        $category = DB::table('categories')->where('id', $id)->lockForUpdate()->first();
        abort_unless($category && $category->active && in_array($category->ticket_type, [$type, 'both'], true), 422, 'Choose a compatible active category.');

        return $category;
    }

    public function assignment(User $actor, ?string $assignee, ?string $team, bool $add = false): void
    {
        if ($team) {
            abort_unless(DB::table('teams')->where('id', $team)->where('active', true)->lockForUpdate()->exists(), 422, 'Choose an active team.');
        }
        if ($assignee) {
            $staff = User::whereKey($assignee)->lockForUpdate()->first();
            abort_unless($staff && $staff->active && $staff->staff(), 422, 'Choose active support staff.');
            if ($team && ! DB::table('team_members')->where('team_id', $team)->where('user_id', $assignee)->exists()) {
                abort_unless($add, 422, 'Agent must belong to the team.');
                Access::require($actor, 'users.manage', true);
                DB::table('team_members')->insert(['team_id' => $team, 'user_id' => $assignee]);
                Access::audit($actor, 'team_member_added', $assignee, ['team_id' => $team]);
            }
        }
    }

    public function create(User $actor, array $data): Ticket
    {
        return DB::transaction(function () use ($actor, $data) {
            $actor = Access::actor($actor);
            $requester = $data['requester_id'] ?? $actor->id;
            $type = $data['type'];
            if ($requester !== $actor->id) {
                abort_unless($actor->staff(), 403);
                Access::require($actor, 'tickets.create_on_behalf');
            } else {
                Access::require($actor, $type === 'internal_it' ? 'tickets.create_internal' : 'tickets.create_customer');
            }
            $owner = User::whereKey($requester)->where('active', true)->firstOrFail();
            abort_if(($owner->roleCode() === 'employee' && $type !== 'internal_it') || ($owner->roleCode() === 'customer' && $type !== 'customer_support'), 422);
            $category = $this->category($data['category_id'], $type);
            $team = $data['team_id'] ?? $category->default_team_id;
            $assignee = $data['assignee_id'] ?? null;
            if (! $actor->staff()) {
                abort_if(isset($data['team_id']) || isset($data['assignee_id']), 403);
                $assignee = null;
                $team = $category->default_team_id;
            } elseif ($assignee || isset($data['team_id'])) {
                Access::require($actor, 'tickets.assign');
            }
            if ($actor->roleCode() === 'support_agent') {
                if ($team && ! DB::table('team_members')->where('team_id', $team)->where('user_id', $actor->id)->exists()) {
                    abort_if(isset($data['team_id']), 403);
                    $team = null;
                }if (! $team) {
                    abort_if($assignee && $assignee !== $actor->id, 403);
                    Access::require($actor, 'tickets.assign');
                    $assignee = $actor->id;
                }
            }
            $this->assignment($actor, $assignee, $team);
            $counter = DB::table('ticket_sequences')->where('scope', 'server')->lockForUpdate()->firstOrFail();
            DB::table('ticket_sequences')->where('scope', 'server')->increment('next_value');
            $ticket = Ticket::create(['reference' => 'TCK-'.str_pad((string) $counter->next_value, 6, '0', STR_PAD_LEFT), 'title' => trim($data['title']), 'description' => trim($data['description']), 'type' => $type, 'category_id' => $category->id, 'priority' => $data['priority'] ?? 'medium', 'requester_id' => $requester, 'creator_id' => $actor->id, 'team_id' => $team, 'assignee_id' => $assignee, 'status' => 'open', 'version' => 1]);
            DB::table('ticket_sla')->insert(['ticket_id' => $ticket->id, 'created_at' => now(), 'cycle' => 1, 'cycle_started_at' => now()]);
            DB::table('sla_cycles')->insert(['id' => (string) Str::uuid(), 'ticket_id' => $ticket->id, 'cycle' => 1, 'started_at' => now()]);
            $this->activity($ticket, $actor, 'created', 'Ticket created.');
            Outbox::record('ticket.created', $ticket, $ticket->id.':created');
            app(SlaEngine::class)->start($ticket);
            app(NotificationService::class)->flush($ticket);
            if ($ticket->assignee_id || $ticket->team_id) {
                app(NotificationService::class)->notify($ticket, 'ticket_assigned', 'Ticket assigned', 'initial-assignment:'.$ticket->id);
            }

            DB::afterCommit(function () use ($actor, $ticket) {
                try { app(\App\Services\AI\Assistant::class)->automatic($actor,$ticket); }
                catch (\Throwable $error) { \Illuminate\Support\Facades\Log::warning('Automatic AI analysis was not queued', ['reason' => $error instanceof \Symfony\Component\HttpKernel\Exception\HttpExceptionInterface ? $error->getStatusCode() : 'unavailable']); }
            });
            return $ticket;
        }, 3);
    }

    public function edit(User $actor, string $id, array $data): Ticket
    {
        return $this->write($actor, $id, $data['version'], function ($actor, $ticket) use ($data) {
            $this->active($ticket);
            $this->policy->staffAction($actor, $ticket, 'tickets.edit');
            $priority = $data['priority'] ?? $ticket->priority;
            if ($ticket->priority !== $priority) {
                Access::require($actor, 'tickets.change_priority');
            }if ($ticket->category_id !== $data['category_id']) {
                Access::require($actor, 'tickets.change_category');
                $this->category($data['category_id'], $ticket->type);
            }
            $old = $ticket->only(['title', 'description', 'category_id', 'priority']);
            $ticket->fill(['title' => trim($data['title']), 'description' => trim($data['description']), 'category_id' => $data['category_id'], 'priority' => $priority]);
            $this->activity($ticket, $actor, 'edited', 'Ticket details updated.', 'public', $old, $ticket->only(array_keys($old)));
        });
    }

    public function assign(User $actor, string $id, array $data): Ticket
    {
        return $this->write($actor, $id, $data['version'], function ($actor, $ticket) use ($data) {
            $this->active($ticket);
            $this->policy->staffAction($actor, $ticket, 'tickets.assign');
            $team = $data['team_id'] ?? null;
            $assignee = $data['assignee_id'] ?? null;
            if ($actor->roleCode() === 'automation') {
                app(Integration::class)->assertDestination($ticket, $data);
            } elseif ($actor->roleCode() !== 'administrator') {
                if ($team !== $ticket->team_id) {
                    abort_unless($team && DB::table('team_members')->where('team_id', $team)->where('user_id', $actor->id)->exists(), 403);
                }
                if (! $team) {
                    abort_unless($assignee === $actor->id, 403);
                }
            }
            $this->assignment($actor, $assignee, $team, $data['add_to_team'] ?? false);
            $old = $ticket->only(['assignee_id', 'team_id']);
            $ticket->fill(['assignee_id' => $assignee, 'team_id' => $team]);
            $this->activity($ticket, $actor, 'assigned', 'Assignment updated.', 'public', $old, $ticket->only(['assignee_id', 'team_id']));
        });
    }

    public function transition(User $actor, string $id, array $data): Ticket
    {
        return $this->write($actor, $id, $data['version'], function ($actor, $ticket) use ($data) {
            $next = $data['status'];
            $reason = trim($data['reason'] ?? '');
            $current = $ticket->status;
            $transitions = ['open' => ['in_progress', 'pending', 'resolved', 'cancelled'], 'in_progress' => ['pending', 'resolved', 'cancelled'], 'pending' => ['open', 'in_progress', 'resolved', 'cancelled'], 'resolved' => ['closed', 'open'], 'closed' => ['open'], 'cancelled' => ['open']];
            abort_unless(in_array($next, $transitions[$current], true), 422, 'Invalid transition.');
            $reopen = $next === 'open' && in_array($current, ['resolved', 'closed', 'cancelled'], true);
            if ($reopen) {
                abort_unless($reason !== '', 422, 'Reopening requires a reason.');
                if ($current === 'resolved') {
                    abort_unless($ticket->resolved_at && $ticket->resolved_at->greaterThanOrEqualTo(now()->subDays(7)), 422, 'Seven-day reopening window ended.');
                    if ($actor->id === $ticket->requester_id) {
                        Access::require($actor, 'tickets.reply_own');
                    } else {
                        $this->policy->staffAction($actor, $ticket, 'tickets.update_status');
                    }
                } else {
                    Access::require($actor, 'tickets.update_status', true);
                    abort_unless($this->policy->staff($actor, $ticket), 403);
                }
            } else {
                $this->policy->staffAction($actor, $ticket, $next === 'resolved' ? 'tickets.resolve' : 'tickets.update_status');
                if (in_array($next, ['pending', 'resolved', 'cancelled'], true)) {
                    abort_unless($reason !== '', 422, 'Reason required.');
                }
            }
            $sla = DB::table('ticket_sla')->where('ticket_id', $ticket->id)->lockForUpdate()->firstOrFail();
            if ($current === 'pending') {
                DB::table('sla_pauses')->where('ticket_id', $ticket->id)->whereNull('ended_at')->update(['ended_at' => now()]);
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['pending_started_at' => null, 'pending_resume_status' => null, 'pending_reason' => null]);
            }
            if ($next === 'pending') {
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['pending_started_at' => now(), 'pending_resume_status' => $current, 'pending_reason' => $reason]);
                DB::table('sla_pauses')->insert(['id' => (string) Str::uuid(), 'ticket_id' => $ticket->id, 'cycle' => $sla->cycle, 'started_at' => now(), 'reason' => ($data['awaiting_requester'] ?? true) ? 'awaiting_requester' : 'other']);
            }
            if ($next === 'resolved') {
                $ticket->resolved_at = now();
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['resolved_at' => now()]);
            }
            if ($next === 'closed') {
                $ticket->closed_at = now();
            }if ($next === 'cancelled') {
                $ticket->cancelled_at = now();
            }
            if (in_array($next, ['resolved', 'closed', 'cancelled'], true)) {
                DB::table('sla_cycles')->where('ticket_id', $ticket->id)->where('cycle', $sla->cycle)->update(['resolved_at' => $next === 'resolved' ? now() : $sla->resolved_at, 'ended_at' => now(), 'end_status' => $next]);
            }
            if ($reopen) {
                $ticket->fill(['resolved_at' => null, 'closed_at' => null, 'cancelled_at' => null, 'reopened_at' => now()]);
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['cycle' => $sla->cycle + 1, 'cycle_started_at' => now(), 'resolved_at' => null]);
                DB::table('sla_cycles')->insert(['id' => (string) Str::uuid(), 'ticket_id' => $ticket->id, 'cycle' => $sla->cycle + 1, 'started_at' => now(), 'first_response_at' => $sla->first_response_at]);
            }
            $ticket->status = $next;
            $this->activity($ticket, $actor, $reopen ? 'reopened' : 'status_changed', "$current → $next".($reason !== '' ? ": $reason" : ''), 'public', ['status' => $current], ['status' => $next]);
        });
    }

    public function reply(User $actor, string $id, array $data): Ticket
    {
        return $this->write($actor, $id, $data['version'], function ($actor, $ticket) use ($data) {
            $this->active($ticket);
            $internal = $data['internal'] ?? false;
            $staff = $this->policy->staff($actor, $ticket);
            if ($internal) {
                $this->policy->staffAction($actor, $ticket, 'tickets.internal_notes');
            } else {
                Access::require($actor, $staff ? 'tickets.respond' : 'tickets.reply_own');
                abort_unless($staff || $actor->id === $ticket->requester_id, 403);
            }
            $commentId = (string) Str::uuid();
            $ticket->setRelation('reply_result', (object) ['id' => $commentId]);
            DB::table('comments')->insert(['id' => $commentId, 'ticket_id' => $ticket->id, 'author_id' => $actor->id, 'body' => trim($data['body']), 'visibility' => $internal ? 'internal' : 'public', 'created_at' => now(), 'updated_at' => now()]);
            $sla = DB::table('ticket_sla')->where('ticket_id', $ticket->id)->firstOrFail();
            if (! $internal && $staff && $actor->id !== $ticket->requester_id && ! $sla->first_response_at) {
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['first_response_at' => now()]);
                DB::table('sla_cycles')->where('ticket_id', $ticket->id)->where('cycle', $sla->cycle)->update(['first_response_at' => now()]);
            }
            if (! $internal && $actor->id === $ticket->requester_id && $ticket->status === 'pending') {
                $ticket->status = in_array($sla->pending_resume_status, ['open', 'in_progress'], true) ? $sla->pending_resume_status : 'open';
                DB::table('sla_pauses')->where('ticket_id', $ticket->id)->whereNull('ended_at')->update(['ended_at' => now()]);
                DB::table('ticket_sla')->where('ticket_id', $ticket->id)->update(['pending_started_at' => null, 'pending_resume_status' => null, 'pending_reason' => null]);
            }
            $this->activity($ticket, $actor, $internal ? 'internal_note' : 'reply_added', $internal ? 'Internal note added.' : 'Public reply added.', $internal ? 'internal' : 'public');
        });
    }

    public static function rows($rows): array
    {
        return collect($rows)->map(function ($row) {
            $row = (array) $row;
            foreach (['created_at', 'updated_at', 'occurred_at', 'resolved_at'] as $key) {
                if (isset($row[$key])) {
                    $row[$key] = Carbon::parse($row[$key], 'UTC')->toISOString();
                }
            }

            return $row;
        })->all();
    }
}
