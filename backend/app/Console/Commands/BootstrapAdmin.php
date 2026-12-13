<?php

namespace App\Console\Commands;

use App\Models\User;
use App\Services\Access;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class BootstrapAdmin extends Command
{
    protected $signature = 'ticketflow:bootstrap-admin';

    protected $description = 'Interactively create the first administrator; no default credentials';

    public function handle(): int
    {
        $name = trim($this->ask('Full name'));
        $username = mb_strtolower(trim($this->ask('Username')));
        $password = $this->secret('Password (12–72 bytes)');
        $confirmation = $this->secret('Confirm password');
        if ($name === '' || mb_strlen($name) > 100 || ! preg_match('/^[a-z0-9][a-z0-9_.-]{2,39}$/', $username) || strlen($password) < 12 || strlen($password) > 72 || $password !== $confirmation) {
            $this->error('Invalid name, username or password confirmation.');

            return 1;
        }
        DB::transaction(function () use ($name, $username, $password) {
            Access::adminLock();
            abort_if(User::exists(), 409, 'Bootstrap is only available before any accounts exist.');
            $role = DB::table('roles')->where('code', 'administrator')->value('id');
            abort_unless($role, 409, 'Run the database seeder first.');
            $user = User::create(['name' => $name, 'username' => $username, 'password_hash' => Hash::make($password), 'role_id' => $role, 'active' => true, 'must_change_password' => false]);
            Access::audit(null, 'administrator_bootstrapped', $user->id);
        });
        $this->info('Administrator created.');

        return 0;
    }
}
