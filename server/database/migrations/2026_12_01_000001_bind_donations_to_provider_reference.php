<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('donations', function (Blueprint $table) {
            $table->string('payment_reference')->nullable();
            $table->unique(['payment_gateway', 'payment_reference'], 'donations_gateway_reference_unique');
        });
    }

    public function down(): void
    {
        Schema::table('donations', function (Blueprint $table) {
            $table->dropUnique('donations_gateway_reference_unique');
            $table->dropColumn('payment_reference');
        });
    }
};
