<?php

namespace App\Console\Commands;

use App\Services\Automation\Outbox;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class DeliverAutomation extends Command
{
    protected $signature = 'ticketflow:deliver-automation {--limit=25}';

    protected $description = 'Deliver a bounded automation outbox batch without blocking ticket operations';

    public function handle(): int
    {
        $limit = filter_var($this->option('limit'), FILTER_VALIDATE_INT);
        if (! $limit || $limit < 1 || $limit > 100) {
            return 1;
        }$result = app(Outbox::class)->deliver($limit);
        DB::table('automation_nonces')->where('expires_at', '<', now())->limit(1000)->delete();
        $this->info(json_encode($result));

        return 0;
    }
}
