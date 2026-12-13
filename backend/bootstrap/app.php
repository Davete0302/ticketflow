<?php

use App\Http\Middleware\ActiveAccount;
use App\Http\Middleware\AutomationSignature;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(web: __DIR__.'/../routes/web.php', api: __DIR__.'/../routes/api.php', commands: __DIR__.'/../routes/console.php', health: '/up')
    ->withMiddleware(function (Middleware $m) {
        $m->alias(['active' => ActiveAccount::class, 'automation.signature' => AutomationSignature::class]);
        $m->trimStrings(except: ['current']);
    })
    ->withExceptions(function (Exceptions $e) {
        $e->shouldRenderJsonWhen(fn (Request $r) => $r->is('api/*') || $r->expectsJson());
        // Never include exception messages, SQL bindings, request data or tokens in logs.
        $e->report(function (Throwable $error) {
            Log::error('TicketFlow operation failed', ['exception_type' => get_class($error)]);

            return false;
        });
        $e->render(function (Throwable $error, Request $r) {
            if (! $r->is('api/*')) {
                return null;
            }
            $status = $error instanceof ValidationException ? 422 : ($error instanceof AuthenticationException ? 401 : ($error instanceof AuthorizationException ? 403 : ($error instanceof HttpExceptionInterface ? $error->getStatusCode() : 500)));
            $message = match ($status) {
                401 => 'Session expired. Sign in again.',403 => 'Action not permitted or password change required.',404 => 'Resource unavailable.',409 => 'This record changed. Refresh before trying again.',422 => 'Validation failed.',429 => 'Too many requests. Try again later.',default => 'The server could not complete the operation.'
            };

            return response()->json(['message' => $message, 'errors' => $error instanceof ValidationException ? $error->errors() : null], $status);
        });
    })->create();
