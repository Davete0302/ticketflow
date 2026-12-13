<?php

namespace App\Events;

use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcastNow;

class WorkspaceChanged implements ShouldBroadcastNow
{
    public function __construct(private array $recipients, private array $metadata) {}

    public function broadcastOn(): array
    {
        return array_map(fn ($channel) => new PrivateChannel($channel), $this->recipients);
    }

    public function broadcastAs(): string
    {
        return 'workspace.changed';
    }

    public function broadcastWith(): array
    {
        return $this->metadata;
    }
}
