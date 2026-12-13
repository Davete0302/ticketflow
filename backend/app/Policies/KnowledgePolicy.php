<?php

namespace App\Policies;

use App\Models\KnowledgeArticle;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;

class KnowledgePolicy
{
    public function manage(User $user): bool
    {
        return $user->active && $user->roleCode() === 'administrator' && $user->canDo('kb.manage');
    }

    public function create(User $user): bool
    {
        return $this->manage($user) || ($user->roleCode() === 'support_agent' && $user->canDo('kb.write'));
    }

    public function update(User $user, KnowledgeArticle $article): bool
    {
        return $this->manage($user) || ($this->create($user) && $article->author_id === $user->id);
    }

    public function scope(Builder $query, User $user): Builder
    {
        if (! $user->active || ! $user->canDo('kb.read')) {
            return $query->whereRaw('0=1');
        }
        if ($this->manage($user)) {
            return $query;
        }
        $audience = match ($user->roleCode()) {
            'customer' => ['customer', 'public'],'employee' => ['internal', 'public'],default => ['internal', 'customer', 'public']
        };

        return $query->where(function ($q) use ($user, $audience) {
            $q->where(fn ($q) => $q->where('status', 'published')->whereIn('visibility', $audience));
            if ($this->create($user)) {
                $q->orWhere('author_id', $user->id);
            }
        });
    }

    public function view(User $user, KnowledgeArticle $article): bool
    {
        return $this->scope(KnowledgeArticle::query(), $user)->whereKey($article->id)->exists();
    }
}
