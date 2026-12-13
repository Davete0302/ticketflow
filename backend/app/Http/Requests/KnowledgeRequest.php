<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class KnowledgeRequest extends FormRequest
{
    public function authorize(): bool
    {
        return $this->user() !== null;
    }

    public function rules(): array
    {
        return ['version' => $this->isMethod('POST') ? 'sometimes|integer|min:1' : 'required|integer|min:1', 'title' => 'required|string|min:1|max:200', 'slug' => 'sometimes|string|regex:/^[a-z0-9]+(?:-[a-z0-9]+)*$/|max:220', 'summary' => 'required|string|min:1|max:1000', 'body' => 'required|string|min:1|max:60000', 'category_id' => 'required|uuid', 'visibility' => 'required|in:internal,customer,public', 'status' => 'required|in:draft,published,archived'];
    }
}
