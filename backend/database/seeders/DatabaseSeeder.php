<?php

namespace Database\Seeders;

use App\Services\Access;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        DB::transaction(function () {
            foreach (Access::PERMISSIONS as $code) {
                DB::table('permissions')->insertOrIgnore(['id' => (string) Str::uuid(), 'code' => $code, 'description' => $code, 'created_at' => now(), 'updated_at' => now()]);
            }
            foreach (Access::ROLES as $role) {
                DB::table('roles')->insertOrIgnore(['id' => (string) Str::uuid(), 'code' => $role, 'name' => ucwords(str_replace('_', ' ', $role)), 'created_at' => now(), 'updated_at' => now()]);
                $id = DB::table('roles')->where('code', $role)->value('id');
                foreach (Access::defaults($role) as $code) {
                    DB::table('role_permissions')->insertOrIgnore(['role_id' => $id, 'permission_id' => DB::table('permissions')->where('code', $code)->value('id')]);
                }
            }
            foreach (['internal_it' => ['Hardware', 'Software', 'Network', 'Account Access'], 'customer_support' => ['Product Issue', 'Billing', 'General Support', 'Other']] as $type => $names) {
                foreach ($names as $name) {
                    DB::table('categories')->insertOrIgnore(['id' => (string) Str::uuid(), 'name' => $name, 'ticket_type' => $type, 'active' => true, 'created_at' => now(), 'updated_at' => now()]);
                }
            }
        });
    }
}
