<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\EnhancedReportService;
use Illuminate\Http\Request;

class EnhancedReportController extends Controller
{
    public function __construct(private EnhancedReportService $service) {}

    private function filters(Request $r): array
    {
        return $r->validate(['from' => 'required|date', 'until' => 'required|date', 'type' => 'nullable|in:internal_it,customer_support', 'priority' => 'nullable|in:low,medium,high,critical', 'category_id' => 'nullable|uuid', 'status' => 'nullable|in:open,in_progress,pending,resolved,closed,cancelled', 'team_id' => 'nullable|uuid', 'assignee_id' => 'nullable|uuid', 'interval' => 'nullable|in:day,week,month']);
    }

    public function show(Request $r)
    {
        return $this->service->load($r->user(), $this->filters($r));
    }

    public function csv(Request $r)
    {
        return response($this->service->csv($r->user(), $this->filters($r)))->header('Content-Type', 'text/csv; charset=UTF-8')->header('Content-Disposition', 'attachment; filename="ticketflow-enhanced-report.csv"')->header('Cache-Control', 'no-store');
    }
}
