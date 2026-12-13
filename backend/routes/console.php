<?php

use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Schedule::command('ticketflow:evaluate-sla --limit=100')->everyMinute()->withoutOverlapping(5);

Schedule::command('ticketflow:deliver-ai --limit=2')->everyTenSeconds()->withoutOverlapping(3);

Schedule::command('ticketflow:deliver-automation --limit=25')->everyMinute()->withoutOverlapping(10);
