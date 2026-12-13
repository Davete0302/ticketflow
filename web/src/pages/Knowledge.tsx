import { label } from '../format';
import { useState } from 'react';
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { api } from '../api';
import { useAuth } from '../auth';
import { date } from '../models';
import { ActionForm, Badge, choices, ErrorBox, Head, Loading, Panel, Select, Submit, useAction, useLoad } from '../ui';
interface Category {
    id: string;
    name: string;
    active: boolean | number;
}
interface Article {
    id: string;
    title: string;
    slug: string;
    summary: string;
    body: string;
    category_id: string;
    category_name: string;
    visibility: string;
    status: string;
    version: number;
    author_name: string;
    editor_name: string;
    updated_at: string;
    can_edit: boolean;
}
interface CategoryResult {
    categories: Category[];
    can_manage: boolean;
}
interface ArticleResult {
    article: Article;
    feedback: {
        helpful: number;
        not_helpful: number;
        mine: boolean | number | null;
    };
}
export function KnowledgeList() {
    const auth = useAuth();
    const [params, setParams] = useSearchParams(), [search, setSearch] = useState(params.get('search') || ''), state = useLoad<{
        articles: Article[];
        total: number;
        can_create: boolean;
        can_manage_categories: boolean;
    }>(`knowledge/articles?${params}`), cats = useLoad<CategoryResult>('knowledge/categories');
    const page = Number(params.get('page') || 0);
    function filter(key: string, value: string) {
        const next = new URLSearchParams(params);
        if (value)
            next.set(key, value);
        else
            next.delete(key);
        if (key !== 'page')
            next.delete('page');
        setParams(next);
    }
    return <><Head title="Knowledge Base" description="Troubleshooting guides and help articles available to your account.">{state.data?.can_create && <Link className="button primary" to="/knowledge/new">Create Article</Link>}{cats.data?.can_manage && <Link className="button" to="/knowledge/categories">Categories</Link>}{auth.can('ai.use') && <Link className="button" to="/ai-assistant">Ask the Knowledge Base</Link>}</Head><Panel title="Search Articles"><ActionForm className="search-row" action={() => filter('search', search)}><input aria-label="Search Knowledge Base" placeholder="Search titles, summaries and article content…" maxLength={200} value={search} onChange={e => setSearch(e.target.value)}/><button>Search</button></ActionForm><div className="filters"><Select label="Category" value={params.get('category_id') || ''} options={cats.data?.categories || []} onChange={value => filter('category_id', value)}/>{state.data?.can_create && <Select label="Status" value={params.get('status') || ''} options={choices(['draft', 'published', 'archived'])} onChange={value => filter('status', value)}/>}</div></Panel><ErrorBox message={state.error || cats.error}/>{state.loading && <Loading />}{state.data && <><div className="knowledge-grid">{state.data.articles.map(article => <Panel key={article.id} title={article.title}><div className="actions"><Badge value={article.status}/><Badge value={article.visibility}/></div><p className="prose">{article.summary}</p><small>{article.category_name} · Updated {date(article.updated_at)}</small><Link className="button" to={`/knowledge/${article.id}`}>Read Article →</Link></Panel>)}</div>{!state.data.articles.length && <p className="empty">No articles match your authorized view.</p>}<div className="pagination"><span>{state.data.total} articles · Page {page + 1}</span><button disabled={!page} onClick={() => filter('page', String(page - 1))}>Previous</button><button disabled={(page + 1) * 25 >= state.data.total} onClick={() => filter('page', String(page + 1))}>Next</button></div></>}</>;
}
export function KnowledgeDetail() {
    const { id } = useParams(), [revision, setRevision] = useState(0), [history, setHistory] = useState(false), state = useLoad<ArticleResult>(`knowledge/articles/${id}`, revision), action = useAction();
    if (state.error)
        return <ErrorBox message={state.error}/>;
    if (!state.data)
        return <Loading />;
    const { article, feedback } = state.data;
    return <><Head eyebrow="Knowledge Base" title={article.title} description={`${article.category_name} · Version ${article.version}`}><Link className="button" to="/knowledge">All Articles</Link>{article.can_edit && <Link className="button" to={`/knowledge/${id}/edit`}>Manage Article</Link>}</Head><div className="article-reading"><Panel title="Article"><div className="actions"><Badge value={article.status}/><Badge value={article.visibility}/></div><p className="prose"><strong>{article.summary}</strong></p><div className="prose">{article.body}</div><small>Author {article.author_name} · Last editor {article.editor_name} · Updated {date(article.updated_at)} · Slug {article.slug}</small></Panel></div>{article.status === 'published' && <Panel title="Was this helpful?"><p>{feedback.helpful} helpful · {feedback.not_helpful} not helpful</p><div className="actions"><button disabled={action.busy} onClick={() => void action.run(async () => { await api(`knowledge/articles/${id}/feedback`, 'POST', { helpful: true }); setRevision(value => value + 1); })}>Helpful{feedback.mine === true || feedback.mine === 1 ? ' ✓' : ''}</button><button disabled={action.busy} onClick={() => void action.run(async () => { await api(`knowledge/articles/${id}/feedback`, 'POST', { helpful: false }); setRevision(value => value + 1); })}>Not Helpful{feedback.mine === false || feedback.mine === 0 ? ' ✓' : ''}</button></div><ErrorBox message={action.error}/></Panel>}{article.can_edit && <><button onClick={() => setHistory(value => !value)}>{history ? 'Hide' : 'Show'} Revision History</button>{history && <KnowledgeHistory id={article.id}/>}</>}</>;
}
function KnowledgeHistory({ id }: {
    id: string;
}) {
    const [page, setPage] = useState(0), state = useLoad<{
        revisions: {
            id: string;
            version: number;
            created_at: string;
            snapshot: Partial<Article>;
        }[];
        total: number;
    }>(`knowledge/articles/${id}/revisions?page=${page}`);
    return <Panel title="Authorized Revision History"><ErrorBox message={state.error}/>{state.loading && <Loading />}{state.data?.revisions.map(revision => <details key={revision.id}><summary>Version {revision.version} · {date(revision.created_at)}</summary><p>{revision.snapshot.title} · {label(revision.snapshot.status)} · {label(revision.snapshot.visibility)}</p><p className="prose">{revision.snapshot.summary}</p><p className="prose">{revision.snapshot.body}</p></details>)}<div className="actions"><button disabled={!page} onClick={() => setPage(value => value - 1)}>Previous</button><button disabled={!state.data || (page + 1) * 25 >= state.data.total} onClick={() => setPage(value => value + 1)}>Next</button></div></Panel>;
}
export function KnowledgeEditor() { const { id } = useParams(); return id ? <ExistingEditor id={id}/> : <KnowledgeForm />; }
function ExistingEditor({ id }: {
    id: string;
}) { const state = useLoad<ArticleResult>(`knowledge/articles/${id}`); return state.error ? <ErrorBox message={state.error}/> : state.data ? <KnowledgeForm article={state.data.article}/> : <Loading />; }
function KnowledgeForm({ article }: {
    article?: Article;
}) {
    const auth = useAuth(), navigate = useNavigate(), cats = useLoad<CategoryResult>('knowledge/categories'), action = useAction(), [title, setTitle] = useState(article?.title || ''), [slug, setSlug] = useState(article?.slug || ''), [summary, setSummary] = useState(article?.summary || ''), [body, setBody] = useState(article?.body || ''), [category, setCategory] = useState(article?.category_id || ''), [visibility, setVisibility] = useState(article?.visibility || 'internal'), [status, setStatus] = useState(article?.status || 'draft'), [preview, setPreview] = useState(false);
    if (article ? !article.can_edit : !auth.can('kb.write') && !auth.can('kb.manage'))
        return <ErrorBox message="Article authoring is not permitted."/>;
    return <><Head title={article ? 'Edit Article' : 'Create Article'} description="Plain text only. HTML is displayed as text, never executed."><Link className="button" to={article ? `/knowledge/${article.id}` : '/knowledge'}>Cancel</Link><button onClick={() => setPreview(value => !value)}>{preview ? 'Edit text' : 'Preview'}</button></Head><Panel title={preview ? 'Safe preview' : 'Article content'}>{preview ? <><h2>{title}</h2><p className="prose">{summary}</p><div className="prose">{body}</div></> : <ActionForm action={() => void action.run(async () => {
                const result = await api<{
                    data: Article;
                }>(article ? `knowledge/articles/${article.id}` : 'knowledge/articles', article ? 'PATCH' : 'POST', { title, ...(slug ? { slug } : {}), summary, body, category_id: category, visibility, status, ...(article ? { version: article.version } : {}) });
                navigate(`/knowledge/${result.data.id}`);
            })}><label>Title<input required maxLength={200} value={title} onChange={e => setTitle(e.target.value)}/></label><label>Slug (leave blank to generate on creation)<input maxLength={220} pattern="[a-z0-9]+(-[a-z0-9]+)*" value={slug} onChange={e => setSlug(e.target.value)}/></label><label>Summary<textarea required maxLength={1000} rows={3} value={summary} onChange={e => setSummary(e.target.value)}/></label><label>Body<textarea required maxLength={60000} rows={16} value={body} onChange={e => setBody(e.target.value)}/></label><div className="filters"><Select label="Category" required empty="Choose category" value={category} options={article && !cats.data?.categories.some(c => c.id === article.category_id) ? [...(cats.data?.categories || []), { id: article.category_id, name: article.category_name }] : cats.data?.categories || []} onChange={setCategory}/><Select label="Visibility" required value={visibility} options={choices(['internal', 'customer', 'public'])} onChange={setVisibility}/><Select label="Status" required value={status} options={choices(['draft', 'published', 'archived'])} onChange={setStatus}/></div><small>Public articles are available to authenticated users only. Unpublishing uses Draft; archiving preserves history. Concurrent edits return a version conflict.</small><ErrorBox message={action.error || cats.error}/><Submit busy={action.busy}>{status === 'draft' ? 'Save Draft' : status === 'published' ? 'Publish Article' : 'Archive Article'}</Submit></ActionForm>}</Panel></>;
}
export function KnowledgeCategories() {
    const [revision, setRevision] = useState(0), [selected, setSelected] = useState<Category>(), [name, setName] = useState(''), [active, setActive] = useState(true), state = useLoad<CategoryResult>('knowledge/categories', revision), action = useAction();
    if (state.data && !state.data.can_manage)
        return <ErrorBox message="Administrator knowledge-base management permission is required."/>;
    return <><Head title="Knowledge-base Categories"><Link className="button" to="/knowledge">Articles</Link></Head><ErrorBox message={state.error}/>{state.data?.can_manage && <Panel title={selected ? 'Edit category' : 'Create category'}><ActionForm action={() => void action.run(async () => { await api(selected ? `knowledge/categories/${selected.id}` : 'knowledge/categories', selected ? 'PATCH' : 'POST', { name, active }); setSelected(undefined); setName(''); setActive(true); setRevision(value => value + 1); })}><label>Name<input required maxLength={80} value={name} onChange={e => setName(e.target.value)}/></label><label className="check"><input type="checkbox" checked={active} onChange={e => setActive(e.target.checked)}/>Active</label><ErrorBox message={action.error}/><Submit busy={action.busy}/></ActionForm>{state.data.categories.map(category => <div className="activity-row" key={category.id}><div>{category.name} · {category.active ? 'Active' : 'Inactive'}</div><button onClick={() => { setSelected(category); setName(category.name); setActive(!!category.active); }}>Edit</button></div>)}</Panel>}</>;
}
