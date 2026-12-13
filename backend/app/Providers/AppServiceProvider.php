<?php

namespace App\Providers;

use App\Models\Ticket;
use App\Policies\TicketPolicy;
use Illuminate\Cache\RateLimiting\Limit;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\RateLimiter;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    public function register(): void {}

    public function boot(): void
    {
        require base_path('routes/channels.php');
        Gate::policy(Ticket::class, TicketPolicy::class);
        RateLimiter::for('automation', fn ($r) => Limit::perMinute(120)->by($r->ip()));
        RateLimiter::for('login', fn ($r) => [Limit::perMinute(10)->by($r->ip()), Limit::perMinute(5)->by(hash('sha256', mb_strtolower((string) $r->input('identity')).'|'.$r->ip()))]);
        RateLimiter::for('api', fn ($r) => Limit::perMinute(120)->by($r->user()?->id ?? $r->ip()));
    }
}
