<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class TicketRequest extends FormRequest
{
    public function authorize(): bool
    {
        return $this->user() !== null;
    }

    public function rules(): array
    {
        $method = $this->route()->getActionMethod();
        $rules = ['version' => 'required|integer|min:1'];
        if ($method === 'store' || $method === 'update') {
            $rules = array_merge($method === 'store' ? [] : $rules, ['title' => 'required|string|min:1|max:200', 'description' => 'required|string|min:1|max:20000', 'category_id' => 'required|uuid', 'priority' => 'sometimes|in:low,medium,high,critical']);
        }

        return match ($method) {
            'store' => array_merge($rules, ['type' => 'required|in:internal_it,customer_support', 'requester_id' => 'nullable|uuid', 'assignee_id' => 'nullable|uuid', 'team_id' => 'nullable|uuid']),
            'assign' => array_merge($rules, ['assignee_id' => 'nullable|uuid', 'team_id' => 'nullable|uuid', 'add_to_team' => 'sometimes|boolean']),
            'transition' => array_merge($rules, ['status' => 'required|in:open,in_progress,pending,resolved,closed,cancelled', 'reason' => 'nullable|string|max:2000', 'awaiting_requester' => 'sometimes|boolean']),
            'reply' => array_merge($rules, ['body' => 'required|string|min:1|max:20000', 'internal' => 'sometimes|boolean']),
            'upload' => array_merge($rules, ['files' => 'required|array|min:1|max:5', 'files.*' => 'required|file|max:10240', 'internal' => 'sometimes|boolean', 'comment_id' => 'nullable|uuid']),
            default => $rules
        };
    }
}
