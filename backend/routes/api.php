<?php

use App\Http\Controllers\Api\V1\AdministrationController;
use App\Http\Controllers\Api\V1\AiController;
use App\Http\Controllers\Api\V1\AttachmentController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\AutomationController;
use App\Http\Controllers\Api\V1\EnhancedReportController;
use App\Http\Controllers\Api\V1\KnowledgeController;
use App\Http\Controllers\Api\V1\NotificationController;
use App\Http\Controllers\Api\V1\RealtimeController;
use App\Http\Controllers\Api\V1\ReportController;
use App\Http\Controllers\Api\V1\SlaController;
use App\Http\Controllers\Api\V1\TicketController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Broadcast;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function () {
    Route::post('automation/integration/test-claim', [\App\Http\Controllers\Api\V1\TelegramTestController::class, 'claim'])->middleware(['throttle:automation', 'automation.signature:test']);
    Route::prefix('automation/integration')->middleware(['throttle:automation', 'automation.signature'])->group(function () {
        foreach (['prepare', 'route', 'claim', 'complete', 'daily', 'log'] as $action) {
            Route::post($action, [AutomationController::class, $action]);
        }
    });
    Route::prefix('ai/integration')->middleware(['throttle:automation', 'automation.signature:ai'])->group(function () {
        Route::post('claim', [AiController::class, 'claim']);
        Route::post('complete', [AiController::class, 'complete']);
    });
    Route::get('health', fn () => ['application' => 'ticketflow', 'api_version' => 1]);
    Route::post('login', [AuthController::class, 'login'])->middleware('throttle:login');
    Route::middleware(['auth:sanctum', 'active', 'throttle:api'])->group(function () {
        Route::post('broadcasting/auth', function (Request $request) {
            abort_unless(config('broadcasting.default') === 'reverb', 503);
            $request->validate(['socket_id' => ['required', 'regex:/^\d+\.\d+$/'], 'channel_name' => ['required', 'regex:/^private-users\.[0-9a-f-]{36}\.\d+$/']]);

            return Broadcast::auth($request);
        });
        foreach (['settings', 'health', 'executions', 'usage'] as $action) {
            Route::get('ai/'.$action, [AiController::class, $action]);
        }
        Route::patch('ai/settings', [AiController::class, 'saveSettings']);
        Route::post('tickets/{id}/ai/similar-tickets', [AiController::class, 'similar'])->whereUuid('id');
        Route::get('tickets/{id}/ai/recommendations', [AiController::class, 'recommendations'])->whereUuid('id');
        Route::post('tickets/{id}/ai/{operation}', [AiController::class, 'enqueue'])->whereUuid('id')->where('operation', 'classify|summarize|suggest-reply|recommend-routing');
        Route::post('ai/knowledge-base/ask', [AiController::class, 'ask']);
        Route::get('ai/requests/{id}', [AiController::class, 'show'])->whereUuid('id');
        Route::post('ai/requests/{id}/cancel', [AiController::class, 'cancel'])->whereUuid('id');
        Route::post('ai/recommendations/{id}/{decision}', [AiController::class, 'review'])->whereUuid('id')->where('decision', 'accept|reject');
        Route::post('automation/telegram-test', [\App\Http\Controllers\Api\V1\TelegramTestController::class, 'send'])->middleware('throttle:3,1');
        Route::get('automation/options', [AutomationController::class, 'options']);
        Route::post('automation/check-connection', [AutomationController::class, 'checkConnection'])->middleware('throttle:10,1');
        Route::get('automation', [AutomationController::class, 'index']);
        Route::put('automation', [AutomationController::class, 'save']);
        Route::post('automation/events/{id}/retry', [AutomationController::class, 'retry'])->whereUuid('id');
        Route::get('realtime/config', [RealtimeController::class, 'config']);
        Route::get('knowledge/articles', [KnowledgeController::class, 'index']);
        Route::post('knowledge/articles', [KnowledgeController::class, 'save']);
        Route::get('knowledge/articles/{id}', [KnowledgeController::class, 'show'])->whereUuid('id');
        Route::patch('knowledge/articles/{id}', [KnowledgeController::class, 'save'])->whereUuid('id');
        Route::get('knowledge/articles/{id}/revisions', [KnowledgeController::class, 'revisions'])->whereUuid('id');
        Route::post('knowledge/articles/{id}/feedback', [KnowledgeController::class, 'feedback'])->whereUuid('id');
        Route::get('knowledge/categories', [KnowledgeController::class, 'categories']);
        Route::post('knowledge/categories', [KnowledgeController::class, 'category']);
        Route::patch('knowledge/categories/{id}', [KnowledgeController::class, 'category'])->whereUuid('id');
        Route::get('reports/enhanced', [EnhancedReportController::class, 'show']);
        Route::get('reports/enhanced/export', [EnhancedReportController::class, 'csv']);
        Route::get('sla-policies', [SlaController::class, 'index']);
        Route::post('sla-policies', [SlaController::class, 'save']);
        Route::patch('sla-policies/{id}', [SlaController::class, 'save'])->whereUuid('id');
        Route::get('tickets/{id}/sla', [SlaController::class, 'ticket'])->whereUuid('id');
        Route::get('notifications', [NotificationController::class, 'index']);
        Route::get('notifications/unread-count', [NotificationController::class, 'count']);
        Route::post('notifications/read-all', [NotificationController::class, 'all']);
        Route::post('notifications/{id}/read', [NotificationController::class, 'read'])->whereUuid('id');
        Route::get('me', [AuthController::class, 'me']);
        Route::post('logout', [AuthController::class, 'logout']);
        Route::patch('profile', [AuthController::class, 'profile']);
        Route::post('password', [AuthController::class, 'password']);
        Route::get('tickets/options', [TicketController::class, 'options']);
        Route::get('tickets', [TicketController::class, 'index']);
        Route::post('tickets', [TicketController::class, 'store']);
        Route::get('tickets/{id}', [TicketController::class, 'show'])->whereUuid('id');
        Route::patch('tickets/{id}', [TicketController::class, 'update'])->whereUuid('id');
        Route::post('tickets/{id}/assignment', [TicketController::class, 'assign'])->whereUuid('id');
        Route::post('tickets/{id}/transition', [TicketController::class, 'transition'])->whereUuid('id');
        Route::post('tickets/{id}/comments', [TicketController::class, 'reply'])->whereUuid('id');
        Route::get('tickets/{id}/activity', [TicketController::class, 'activity'])->whereUuid('id');
        Route::post('tickets/{id}/attachments', [AttachmentController::class, 'upload'])->whereUuid('id');
        Route::get('attachments/{id}', [AttachmentController::class, 'download'])->whereUuid('id');
        Route::get('dashboard', [ReportController::class, 'dashboard']);
        Route::get('reports', [ReportController::class, 'reports']);
        Route::get('reports/export', [ReportController::class, 'csv']);
        Route::get('users', [AdministrationController::class, 'users']);
        Route::post('users', [AdministrationController::class, 'saveUser']);
        Route::patch('users/{id}', [AdministrationController::class, 'saveUser'])->whereUuid('id');
        Route::post('users/{id}/password', [AdministrationController::class, 'resetPassword'])->whereUuid('id');
        Route::get('administration', [AdministrationController::class, 'index']);
        Route::post('categories', [AdministrationController::class, 'category']);
        Route::patch('categories/{id}', [AdministrationController::class, 'category'])->whereUuid('id');
        Route::post('teams', [AdministrationController::class, 'team']);
        Route::patch('teams/{id}', [AdministrationController::class, 'team'])->whereUuid('id');
    });
});
