<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class Ticket extends Model
{
    public function newUniqueId(): string
    {
        return (string) \Illuminate\Support\Str::uuid();
    }
    use HasUuids;

    protected $guarded = [];

    protected function casts(): array
    {
        return ['version' => 'integer', 'resolved_at' => 'datetime', 'closed_at' => 'datetime', 'cancelled_at' => 'datetime', 'reopened_at' => 'datetime'];
    }
}
