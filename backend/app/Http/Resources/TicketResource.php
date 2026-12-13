<?php

namespace App\Http\Resources;

use App\Services\SlaEngine;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\DB;

class TicketResource extends JsonResource
{
    public function toArray($request): array
    {
        $row = $this->resource->toArray();
        $row['sla'] = app(SlaEngine::class)->current($this->resource);
        $row['category_name'] = DB::table('categories')->where('id', $this->category_id)->value('name');
        foreach (['requester', 'creator', 'assignee'] as $key) {
            $row[$key.'_name'] = DB::table('users')->where('id', $this->{$key.'_id'})->value('name');
        }$row['team_name'] = DB::table('teams')->where('id', $this->team_id)->value('name');

        return $row;
    }
}
