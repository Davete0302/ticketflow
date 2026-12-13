<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Concerns\HasUuids;
use Illuminate\Database\Eloquent\Model;

class KnowledgeFeedback extends Model
{
    use HasUuids;

    protected $table = 'kb_feedback';

    protected $guarded = [];

    protected function casts(): array
    {
        return ['helpful' => 'boolean'];
    }
}
