<?php

namespace App\Console\Commands;

use App\Models\Ticket;
use App\Services\SlaEngine;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class EvaluateSla extends Command
{
    protected $signature = 'ticketflow:evaluate-sla {--limit=100}';

    protected $description = 'Evaluate a bounded, oldest-due batch of applied SLA cycles';

    public function handle(): int
    {
        $limit = filter_var($this->option('limit'), FILTER_VALIDATE_INT);
        if (! $limit || $limit < 1 || $limit > 500) {
            $this->error('Limit must be 1–500.');

            return 1;
        }$rows = DB::table('sla_applications')->where('active', true)->where('next_check_at', '<=', now())->orderBy('next_check_at')->orderBy('id')->limit($limit)->get(['id', 'ticket_id', 'cycle']);
        $processed = 0;
        $failed = 0;
        foreach ($rows as $row) {
            try {
                DB::transaction(function () use ($row) {
                    $ticket = Ticket::whereKey($row->ticket_id)->lockForUpdate()->firstOrFail();
                    if ((int) DB::table('ticket_sla')->where('ticket_id', $ticket->id)->value('cycle') !== (int) $row->cycle) {
                        DB::table('sla_applications')->where('id', $row->id)->update(['active' => false]);

                        return;
                    }app(SlaEngine::class)->sync($ticket);
                }, 3);
                $processed++;
            } catch (\Throwable $error) {
                $failed++;
                Log::warning('SLA evaluation failed', ['application_id' => $row->id, 'exception_type' => get_class($error)]);
                DB::table('sla_applications')->where('id', $row->id)->update(['next_check_at' => now()->addMinutes(5)]);
            }
        }$this->info("SLA applications processed: $processed; failed: $failed.");

        return $failed ? 1 : 0;
    }
}
