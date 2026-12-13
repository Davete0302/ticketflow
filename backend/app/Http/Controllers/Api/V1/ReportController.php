<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\ReportService;
use Illuminate\Http\Request;

class ReportController extends Controller
{
    public function __construct(private ReportService $service) {}

    private function filters(Request $r): array
    {
        return $r->validate(['from' => 'required|date', 'until' => 'required|date', 'type' => 'nullable|in:internal_it,customer_support', 'category_id' => 'nullable|uuid', 'status' => 'nullable|in:open,in_progress,pending,resolved,closed,cancelled', 'priority' => 'nullable|in:low,medium,high,critical', 'assignee_id' => 'nullable|uuid']);
    }

    public function dashboard(Request $r)
    {
        return $this->service->load($r->user(), [], true);
    }

    public function reports(Request $r)
    {
        return $this->service->load($r->user(), $this->filters($r));
    }

    public function csv(Request $r)
    {
        return response($this->service->csv($r->user(), $this->filters($r)))->header('Content-Type', 'text/csv; charset=UTF-8')->header('Content-Disposition', 'attachment; filename="ticketflow-report.csv"')->header('Cache-Control', 'no-store');
    }
}
