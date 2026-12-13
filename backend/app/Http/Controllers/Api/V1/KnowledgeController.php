<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\KnowledgeRequest;
use App\Http\Resources\KnowledgeResource;
use App\Models\KnowledgeArticle as Article;
use App\Models\User;
use App\Policies\KnowledgePolicy;
use App\Services\Access;
use App\Services\Realtime;
use Carbon\CarbonImmutable;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class KnowledgeController extends Controller
{
    public function __construct(private KnowledgePolicy $policy) {}

    private function article(User $user, string $id, bool $lock = false): Article
    {
        $q = $this->policy->scope(Article::query(), $user)->whereKey($id);

        return ($lock ? $q->lockForUpdate() : $q)->firstOrFail();
    }

    private function audience(Article $article): array
    {
        $ids = [];
        foreach (User::where('active', true)->where('must_change_password', false)->lazyById(100) as $user) {
            if ($this->policy->view($user, $article)) {
                $ids[] = $user->id;
            }
        }

return $ids;
    }

    public function index(Request $r)
    {
        Access::require($r->user(), 'kb.read');
        $d = $r->validate(['search' => 'nullable|string|max:200', 'category_id' => 'nullable|uuid', 'status' => 'nullable|in:draft,published,archived', 'page' => 'nullable|integer|min:0|max:100000']);
        $q = $this->policy->scope(Article::query(), $r->user());
        foreach (['category_id', 'status'] as $field) {
            if (isset($d[$field])) {
                $q->where($field, $d[$field]);
            }
        }if (! empty($d['search'])) {
            $term = '%'.str_replace(['\\', '%', '_'], ['\\\\', '\\%', '\\_'], $d['search']).'%';
            $q->where(fn ($q) => $q->where('title', 'like', $term)->orWhere('summary', 'like', $term)->orWhere('body', 'like', $term));
        }$total = (clone $q)->count();

        return ['articles' => KnowledgeResource::collection($q->orderByDesc('updated_at')->orderBy('id')->offset(($d['page'] ?? 0) * 25)->limit(25)->get())->resolve(), 'total' => $total, 'can_create' => $this->policy->create($r->user()), 'can_manage_categories' => $this->policy->manage($r->user())];
    }

    public function show(Request $r, string $id)
    {
        $article = $this->article($r->user(), $id);

        return ['article' => (new KnowledgeResource($article))->resolve(), 'feedback' => ['helpful' => DB::table('kb_feedback')->where('article_id', $id)->where('helpful', true)->count(), 'not_helpful' => DB::table('kb_feedback')->where('article_id', $id)->where('helpful', false)->count(), 'mine' => DB::table('kb_feedback')->where('article_id', $id)->where('user_id', $r->user()->id)->value('helpful')]];
    }

    public function save(KnowledgeRequest $r, ?string $id = null)
    {
        $d = $r->validated();

        return DB::transaction(function () use ($r, $d, $id) {
            $actor = Access::actor($r->user());
            $article = $id ? $this->article($actor, $id, true) : new Article;
            abort_unless($id ? $this->policy->update($actor, $article) : $this->policy->create($actor), 403);
            if ($id) {
                abort_unless($article->version === $d['version'], 409);
            }$before = $id ? $this->audience($article) : [];
            $category = DB::table('kb_categories')->where('id', $d['category_id'])->first();
            abort_unless($category && ($category->active || ($id && $article->category_id === $category->id)), 422, 'Choose an active category.');
            $slug = $d['slug'] ?? ($id ? $article->slug : Str::slug($d['title']));
            if (! $slug) {
                $slug = 'article-'.Str::uuid();
            }abort_if(Article::where('slug', $slug)->when($id, fn ($q) => $q->whereKeyNot($id))->exists(), 422, 'Slug already exists.');
            $article->fill(['title' => $d['title'], 'slug' => $slug, 'summary' => $d['summary'], 'body' => $d['body'], 'category_id' => $d['category_id'], 'visibility' => $d['visibility'], 'status' => $d['status']]);
            if ($id && ! $article->isDirty()) {
                return new KnowledgeResource($article);
            }
            if (! $id) {
                $article->author_id = $actor->id;
                $article->version = 0;
            }$article->editor_id = $actor->id;
            $article->version++;
            if ($article->status === 'published' && ! $article->published_at) {
                $article->published_at = now();
            }$article->save();
            DB::table('kb_revisions')->insert(['id' => (string) Str::uuid(), 'article_id' => $article->id, 'version' => $article->version, 'editor_id' => $actor->id, 'snapshot' => json_encode($article->only(['title', 'slug', 'summary', 'body', 'category_id', 'visibility', 'status', 'published_at'])), 'created_at' => now()]);
            Access::audit($actor, $id ? 'kb_article_updated' : 'kb_article_created', $actor->id, ['article_id' => $article->id, 'version' => $article->version]);
            Realtime::knowledge(array_values(array_unique([...$before, ...$this->audience($article)])));

            return new KnowledgeResource($article);
        }, 3);
    }

    public function revisions(Request $r, string $id)
    {
        $article = $this->article($r->user(), $id);
        abort_unless($this->policy->update($r->user(), $article), 403);
        $page = $r->validate(['page' => 'nullable|integer|min:0|max:100000'])['page'] ?? 0;

        return ['revisions' => DB::table('kb_revisions')->where('article_id', $id)->orderByDesc('version')->offset($page * 25)->limit(25)->get()->map(fn ($row) => [...(array) $row, 'snapshot' => json_decode($row->snapshot, true), 'created_at' => CarbonImmutable::parse($row->created_at, 'UTC')->toISOString()]), 'total' => DB::table('kb_revisions')->where('article_id', $id)->count()];
    }

    public function feedback(Request $r, string $id)
    {
        $d = $r->validate(['helpful' => 'required|boolean']);

        return DB::transaction(function () use ($r, $id, $d) {
            $actor = Access::actor($r->user());
            $article = $this->article($actor, $id, true);
            abort_unless($article->status === 'published', 422);
            DB::table('kb_feedback')->upsert([['id' => (string) Str::uuid(), 'article_id' => $id, 'user_id' => $actor->id, 'helpful' => $d['helpful'], 'created_at' => now(), 'updated_at' => now()]], ['article_id', 'user_id'], ['helpful', 'updated_at']);

            return response()->noContent();
        });
    }

    public function categories(Request $r)
    {
        Access::require($r->user(), 'kb.read');
        $q = DB::table('kb_categories');
        if (! $this->policy->manage($r->user())) {
            $q->where('active', true);
        }if (! $this->policy->create($r->user())) {
            $q->whereIn('id', $this->policy->scope(Article::query(), $r->user())->select('category_id'));
        }$rows = $q->orderBy('name')->limit(501)->get();
        abort_if($rows->count() > 500, 422);

        return ['categories' => $rows, 'can_manage' => $this->policy->manage($r->user())];
    }

    public function category(Request $r, ?string $id = null)
    {
        $d = $r->validate(['name' => 'required|string|min:1|max:80', 'active' => 'required|boolean']);

        return DB::transaction(function () use ($r, $d, $id) {
            Access::adminLock();
            $actor = Access::actor($r->user());
            abort_unless($this->policy->manage($actor), 403);
            if ($id) {
                DB::table('kb_categories')->where('id', $id)->firstOrFail();
            }abort_if(DB::table('kb_categories')->whereRaw('LOWER(TRIM(name))=?', [mb_strtolower(trim($d['name']))])->when($id, fn ($q) => $q->where('id', '!=', $id))->exists(), 422);
            $key = $id ?? (string) Str::uuid();
            $values = ['name' => trim($d['name']), 'active' => $d['active'], 'updated_at' => now()];
            if ($id) {
                DB::table('kb_categories')->where('id', $id)->update($values);
            } else {
                DB::table('kb_categories')->insert(['id' => $key, ...$values, 'created_at' => now()]);
            }Access::audit($actor,'kb_category_updated',$actor->id,['category_id' => $key]);
            Realtime::knowledge(User::where('active',true)->pluck('id')->all());

            return ['id' => $key];
        });
    }
}
