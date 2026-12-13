<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\TicketRequest;
use App\Services\Access;
use App\Services\TicketService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class AttachmentController extends Controller
{
    public function __construct(private TicketService $tickets) {}

    public function upload(TicketRequest $r, string $id)
    {
        $data = $r->validated();
        $paths = [];
        try {
            $ticket = $this->tickets->write($r->user(), $id, $data['version'], function ($actor, $ticket) use ($r, $data, &$paths) {
                $this->tickets->active($ticket);
                $internal = $data['internal'] ?? false;
                $staff = $this->tickets->policy->staff($actor, $ticket);
                if ($internal) {
                    $this->tickets->policy->staffAction($actor, $ticket, 'tickets.internal_notes');
                } else {
                    Access::require($actor, $staff ? 'tickets.respond' : 'tickets.reply_own');
                    abort_unless($staff || $actor->id === $ticket->requester_id, 403);
                }
                if (! empty($data['comment_id'])) {
                    abort_unless(DB::table('comments')->where('id', $data['comment_id'])->where('ticket_id', $ticket->id)->where('author_id', $actor->id)->where('visibility', $internal ? 'internal' : 'public')->exists(), 422);
                }
                foreach ($r->file('files') as $file) {
                    $name = basename(str_replace('\\', '/', $file->getClientOriginalName()));
                    $extension = strtolower(pathinfo($name, PATHINFO_EXTENSION));
                    $bytes = file_get_contents($file->getRealPath());
                    abort_unless(strlen($bytes) > 0 && strlen($bytes) <= 10485760 && mb_strlen($name) <= 180 && ! preg_match('/[\x00-\x1f\x7f<>:"|?*]/', $name), 422, 'Invalid filename or size.');
                    $mime = match ($extension) {
                        'pdf' => str_starts_with($bytes, '%PDF-') && str_contains(substr($bytes, -1024), '%%EOF') ? 'application/pdf' : null,'txt' => mb_check_encoding($bytes, 'UTF-8') && ! preg_match('/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/', $bytes) && ! preg_match('/^\s*(<!doctype\s+html|<html\b|<svg\b|<script\b|<\?xml)/i', $bytes) ? 'text/plain' : null,'png' => str_starts_with($bytes, "\x89PNG\r\n\x1a\n") && getimagesize($file->getRealPath()) ? 'image/png' : null,'jpg','jpeg' => str_starts_with($bytes, "\xff\xd8\xff") && str_ends_with($bytes, "\xff\xd9") && getimagesize($file->getRealPath()) ? 'image/jpeg' : null,default => null
                    };
                    abort_unless($mime, 422, 'File type does not match content.');
                    $key = (string) Str::uuid().'.'.$extension;
                    $path = 'attachments/'.$key;
                    Storage::disk('local')->put($path, $bytes);
                    $paths[] = $path;
                    DB::table('attachments')->insert(['id' => (string) Str::uuid(), 'ticket_id' => $ticket->id, 'comment_id' => $data['comment_id'] ?? null, 'uploader_id' => $actor->id, 'original_name' => $name, 'storage_key' => $key, 'mime_type' => $mime, 'byte_size' => strlen($bytes), 'sha256' => hash('sha256', $bytes), 'visibility' => $internal ? 'internal' : 'public', 'state' => 'ready', 'created_at' => now(), 'updated_at' => now()]);
                    $this->tickets->activity($ticket, $actor, 'attachment_added', 'Attachment added.', $internal ? 'internal' : 'public');
                }
            });

            return ['id' => $ticket->id, 'version' => $ticket->version];
        } catch (\Throwable $error) {
            foreach ($paths as $path) {
                try {
                    Storage::disk('local')->delete($path);
                } catch (\Throwable) {
                }
            }throw $error;
        }
    }

    public function download(Request $r, string $id)
    {
        $row = DB::table('attachments')->where('id', $id)->where('state', 'ready')->firstOrFail();
        $ticket = $this->tickets->visible($r->user(), $row->ticket_id);
        abort_if($row->visibility === 'internal' && ! $this->tickets->policy->staff($r->user(), $ticket), 404);
        abort_unless(preg_match('/^[0-9a-f-]{36}\.(pdf|txt|png|jpg|jpeg)$/', $row->storage_key), 404);
        $path = 'attachments/'.$row->storage_key;
        abort_unless(Storage::disk('local')->exists($path), 404);
        $bytes = Storage::disk('local')->get($path);
        abort_unless(strlen($bytes) === $row->byte_size && hash_equals($row->sha256, hash('sha256', $bytes)), 409);

        return response($bytes)->header('Content-Type',$row->mime_type)->header('Content-Disposition','attachment; filename="attachment.'.pathinfo($row->storage_key,PATHINFO_EXTENSION).'"')->header('X-Content-Type-Options','nosniff')->header('Cache-Control','no-store');
    }
}
