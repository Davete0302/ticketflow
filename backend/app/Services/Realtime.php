<?php

namespace App\Services;

use App\Events\WorkspaceChanged;
use App\Models\Ticket;
use App\Models\User;
use App\Policies\TicketPolicy;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Str;

class Realtime
{
    public static function ai(array $recipients): void
    {
        self::afterCommit(fn () => self::send($recipients, ['resource' => 'ai']));
    }

    public static function knowledge(array $recipients): void
    {
        self::afterCommit(fn () => self::send($recipients, ['resource' => 'knowledge']));
    }

    public static function notifications(array $recipients): void
    {
        self::afterCommit(fn () => self::send($recipients, ['resource' => 'notifications']));
    }

    public static function ticket(string $id, bool $internal = false): void
    {
        self::afterCommit(function () use ($id, $internal) {
            $ticket = Ticket::find($id);
            if (! $ticket) {
                return;
            }$policy = app(TicketPolicy::class);
            // Re-evaluate the authoritative policy at delivery, not subscription time.
            $recipients = [];
            foreach (User::where('active', true)->where('must_change_password', false)->lazyById(100) as $user) {
                if ($internal ? $policy->staff($user, $ticket) : $policy->view($user, $ticket)) {
                    $recipients[] = $user->id;
                }
            }
            self::send($recipients, ['resource' => 'ticket', 'id' => $id, 'version' => $ticket->version]);
        });
    }

    public static function administration(string $action, string $target): void
    {
        if (! preg_match('/^(user_|role_|account_|password_|team_|category_|sla_|automation_)/', $action)) {
            return;
        }
        self::afterCommit(function () use ($action, $target) {
            $users = User::where('active', true)->where('must_change_password', false)->get();
            $admins = [];
            foreach ($users as $user) {
                if ($user->roleCode() === 'administrator' && ($user->canDo('users.manage') || $user->canDo('settings.manage'))) {
                    $admins[] = $user->id;
                }
            }
            self::send($admins, ['resource' => 'administration']);
            // These signals contain no record IDs/content and invalidate stale caches.
            if (str_starts_with($action, 'team_')) {
                self::send($users->pluck('id')->all(), ['resource' => 'access']);
            } elseif (preg_match('/^(user_|role_|account_|password_)/', $action)) {
                self::send([$target], ['resource' => 'access']);
            } elseif (str_starts_with($action, 'category_')) {
                self::send($users->pluck('id')->all(), ['resource' => 'catalog']);
            }
        });
    }

    private static function afterCommit(callable $work): void
    {
        DB::afterCommit(function () use ($work) {
            if (! config('ticketflow.realtime_enabled')) {
                return;
            }
            try {
                $work();
            } catch (\Throwable $error) {
                Log::warning('Realtime delivery unavailable; REST remains authoritative', ['exception_type' => get_class($error)]);
            }
        });
    }

    private static function send(array $recipients, array $metadata): void
    {
        $channels = DB::table('personal_access_tokens')->where('tokenable_type', (new User)->getMorphClass())->whereIn('tokenable_id', array_unique($recipients))->where(fn ($q) => $q->whereNull('expires_at')->orWhere('expires_at', '>', now()))->get(['id', 'tokenable_id'])->map(fn ($token) => 'users.'.$token->tokenable_id.'.'.$token->id)->all();
        self::channels($channels, $metadata);
    }

    public static function revoking(User $user, ?int $except = null, ?int $only = null): void
    {
        $channels = $user->tokens()->when($except, fn ($q) => $q->where('id', '!=', $except))->when($only, fn ($q) => $q->where('id', $only))->get(['id'])->map(fn ($token) => 'users.'.$user->id.'.'.$token->id)->all();
        self::afterCommit(fn () => self::channels($channels, ['resource' => 'access']));
    }

    private static function channels(array $recipients, array $metadata): void
    {
        $payload = ['event_id' => (string) Str::uuid(), ...$metadata];
        foreach (array_chunk(array_values(array_unique($recipients)), 100) as $batch) {
            event(new WorkspaceChanged($batch, $payload));
        }
    }
}
