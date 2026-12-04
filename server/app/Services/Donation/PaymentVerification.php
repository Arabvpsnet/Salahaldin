<?php

namespace App\Services\Donation;

use App\Models\Quran\Donation\Donation;
use Illuminate\Support\Facades\DB;

class PaymentVerification
{
    /** Only call with payment facts obtained from the provider, never callback fields. */
    public function complete(string $gateway, string $reference, int $donationId, mixed $amount, mixed $currency): bool
    {
        if ($reference === '' || ! is_numeric($amount) || ! is_finite((float) $amount) ||
            ! is_string($currency) || ! preg_match('/^[A-Z]{3}$/', strtoupper($currency))) {
            return false;
        }

        return DB::transaction(function () use ($gateway, $reference, $donationId, $amount, $currency) {
            $donation = Donation::query()->whereKey($donationId)->where('payment_gateway', $gateway)
                ->where('payment_reference', $reference)->lockForUpdate()->first();
            $expected = $donation?->transaction;
            if (! $donation || ! $expected ||
                ! in_array($donation->status, ['pending', 'completed'], true) ||
                strtoupper($donation->currency) !== strtoupper($currency) ||
                (int) round((float) $expected->amount * 100) !== (int) round((float) $amount * 100)) {
                return false;
            }
            if ($donation->status !== 'completed') {
                $donation->update(['status' => 'completed']);
            }
            return true;
        });
    }
}
