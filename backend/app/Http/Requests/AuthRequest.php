<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rules\Password;

class AuthRequest extends FormRequest
{
    public function withValidator($validator): void
    {
        $validator->after(function ($validator) {
            foreach (['password', 'current'] as $field) {
                $value = $this->input($field);
                if (is_string($value) && (strlen($value) > 72 || str_contains($value, "\0"))) {
                    $validator->errors()->add($field, 'Passwords must contain at most 72 bytes and no null characters.');
                }
            }
        });
    }
    public function authorize(): bool
    {
        return true;
    }

    protected function prepareForValidation(): void
    {
        if ($this->has('identity')) {
            $this->merge(['identity' => mb_strtolower(trim($this->input('identity')))]);
        }
    }

    public function rules(): array
    {
        return match ($this->route()->getActionMethod()) {
            'login' => ['identity' => 'required|string|max:255', 'password' => 'required|string|max:72'],
            'password' => ['current' => 'required|string|max:72', 'password' => ['required', 'string', 'different:current', 'max:72', Password::min(12)]],
            'profile' => ['name' => 'required|string|min:1|max:100', 'email' => 'nullable|email|max:255'],default => []
        };
    }
}
