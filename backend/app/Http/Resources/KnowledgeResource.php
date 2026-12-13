<?php

namespace App\Http\Resources;

use App\Policies\KnowledgePolicy;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\DB;

class KnowledgeResource extends JsonResource
{
    public function toArray($request): array
    {
        $row = $this->resource->toArray();
        if ($request->route()?->getActionMethod() === 'index') {
            unset($row['body']);
        }
        $row['category_name'] = DB::table('kb_categories')->where('id', $this->category_id)->value('name');
        $row['author_name'] = DB::table('users')->where('id', $this->author_id)->value('name');
        $row['editor_name'] = DB::table('users')->where('id', $this->editor_id)->value('name');
        $row['can_edit'] = app(KnowledgePolicy::class)->update($request->user(), $this->resource);

        return $row;
    }
}
