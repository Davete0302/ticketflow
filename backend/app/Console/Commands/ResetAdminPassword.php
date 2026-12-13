<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Access;
use App\Services\Realtime;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class ResetAdminPassword extends Command
{
    protected $signature = 'ticketflow:reset-admin-password {username} {--check : Confirm the account without modifying it}';

    protected $description = 'Securely reset an existing administrator password and revoke authentication tokens';

    public function handle(): int
    {
        $username = (string) $this->argument('username');
        $user = User::where('username', $username)->first();
        if (! $user || $user->roleCode() !== 'administrator') {
            $this->error('Existing administrator account not found. No changes made.');

            return self::FAILURE;
        }
        $this->info("Confirmed existing administrator: {$user->username} (".($user->active ? 'active' : 'inactive').').');
        if ($this->option('check')) {
            return self::SUCCESS;
        }
        if (! $this->input->isInteractive()) {
            $this->error('Run in an interactive terminal. Password arguments are not supported.');

            return self::FAILURE;
        }

        // Refuse visible-input fallback when the terminal cannot hide passwords.
        $password = $this->secret('New password (12–72 bytes)', false);
        $confirmation = $this->secret('Confirm new password', false);
        if (! is_string($password) || ! is_string($confirmation)
            || strlen($password) < 12 || strlen($password) > 72
            || str_contains($password, "\0") || ! hash_equals($password, $confirmation)) {
            $this->error('Password must be 12–72 bytes and both entries must match. No changes made.');

            return self::FAILURE;
        }

        try {
            $hash = Hash::make($password);
            DB::transaction(function () use ($user, $username, $hash) {
                Access::adminLock();
                $current = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
                abort_unless($current->username === $username && $current->roleCode() === 'administrator', 409);
                $current->update(['password_hash' => $hash, 'must_change_password' => false]);
                Realtime::revoking($current);
                $current->tokens()->delete();
                Access::audit(null, 'password_reset_cli', $current->id);
            }, 3);
        } finally {
            unset($password, $confirmation, $hash);
        }

        $this->info('Password reset. Existing authentication tokens revoked. Account and permissions preserved.');

        return self::SUCCESS;
    }
}
