<?php

namespace App\Services\Automation;

use App\Models\Ticket;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

class Outbox
{
    public static function settings(): array
    {
        $row = DB::table('automation_settings')->where('id', 1)->first();

        return ['enabled' => (bool) $row->enabled, 'version' => (int) $row->version, ...json_decode($row->configuration, true)];
    }

    public static function record(string $type, Ticket $ticket, string $key, array $extra = []): void
    {
        $s = self::settings();
        if (! $s['enabled']) {
            return;
        }
        if (! str_starts_with($type, 'sla.')) {
            self::insert('audit', $type, $ticket->id, $key, ['reference' => $ticket->reference, 'version' => $ticket->version]);
        }
        foreach (['routing', 'critical', 'sla'] as $flow) {
            if (empty($s['workflows'][$flow])) {
                continue;
            }if ($flow === 'routing' && $type !== 'ticket.created') {
                continue;
            }if ($flow === 'critical' && ! in_array($type, ['ticket.created', 'ticket.priority_changed'])) {
                continue;
            }if ($flow === 'sla' && ! str_starts_with($type, 'sla.')) {
                continue;
            }
            self::insert($flow, $type, $ticket->id, $key, ['reference' => $ticket->reference, 'type' => $ticket->type, 'priority' => $ticket->priority, 'status' => $ticket->status, 'version' => $ticket->version, 'created_at' => $ticket->created_at->toISOString(), ...$extra]);
        }
    }

    public static function insert(string $flow, string $type, string $resource, string $key, array $payload): string
    {
        $dedup = hash('sha256', $flow.':'.$key);
        $id = (string) Str::uuid();
        DB::table('automation_events')->insertOrIgnore(['id' => $id, 'dedup' => $dedup, 'workflow' => $flow, 'type' => $type, 'resource_id' => $resource, 'payload' => json_encode($payload), 'status' => match ($flow) {
            'audit' => 'recorded','daily' => 'scheduled',default => 'pending'
        }, 'attempts' => 0, 'next_retry_at' => now(), 'created_at' => now(), 'updated_at' => now()]);

        return DB::table('automation_events')->where('dedup', $dedup)->value('id');
    }

    public function deliver(int $limit): array
    {
        $s = self::settings();
        if (! $s['enabled'] || ! Signature::ready()) {
            return ['delivered' => 0, 'failed' => 0, 'disabled' => true];
        }$counts = ['delivered' => 0, 'failed' => 0];
        $rows = DB::table('automation_events')->whereIn('status', ['pending', 'delivering'])->where('next_retry_at', '<=', now())->orderBy('created_at')->limit($limit)->get();
        foreach ($rows as $candidate) {
            $event = DB::transaction(function () use ($candidate, $s) {
                $row = DB::table('automation_events')->where('id', $candidate->id)->lockForUpdate()->first();
                if (! in_array($row->status, ['pending', 'delivering']) || CarbonImmutable::parse($row->next_retry_at)->isFuture()) {
                    return null;
                }if (empty($s['workflows'][$row->workflow])) {
                    return null;
                }if ($row->attempts >= $row->attempt_limit) {
                    DB::table('automation_events')->where('id', $row->id)->update(['status' => 'failed', 'last_result' => 'attempt_limit', 'updated_at' => now()]);

                    return null;
                }DB::table('automation_events')->where('id', $row->id)->update(['status' => 'delivering', 'attempts' => $row->attempts + 1, 'next_retry_at' => now()->addSeconds(90), 'updated_at' => now()]);

                return $row;
            });
            if (! $event) {
                continue;
            }
            $path = '/webhook/ticketflow-'.$event->workflow;
            $body = json_encode(['event_id' => $event->id, 'event_type' => $event->type, 'workflow' => $event->workflow, 'resource_id' => $event->resource_id, 'created_at' => $event->created_at, 'payload' => json_decode($event->payload, true)], JSON_UNESCAPED_SLASHES);
            try {
                $response = Http::withHeaders(Signature::headers('POST', $path, $body))->connectTimeout(3)->timeout(12)->withoutRedirecting()->withBody($body, 'application/json')->post(rtrim(config('automation.n8n_url'), '/').$path);
                $ok = $response->successful() && $response->json('accepted') === true;
                $transient = $response->status() === 429 || $response->status() >= 500;
                $result = $ok ? 'accepted' : ($transient ? 'temporary_network_failure' : 'business_rule_rejection');
            } catch (\Throwable) {
                $ok = false;
                $transient = true;
                $result = 'temporary_network_failure';
            }
            $attempt = $event->attempts + 1;
            $status = $ok ? 'delivered' : ($transient && $attempt < $event->attempt_limit ? 'pending' : 'failed');
            DB::table('automation_events')->where('id', $event->id)->update(['status' => $status, 'last_result' => $result, 'next_retry_at' => $status === 'pending' ? now()->addSeconds(min(3600, 30 * 2 ** $attempt)) : null, 'updated_at' => now()]);
            $counts[$ok ? 'delivered' : 'failed']++;
        }

        return $counts;
    }
}
