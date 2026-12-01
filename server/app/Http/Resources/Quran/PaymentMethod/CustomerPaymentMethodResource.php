<?php

namespace App\Http\Resources\Quran\PaymentMethod;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class CustomerPaymentMethodResource extends JsonResource
{
    /**
     * Transform the resource into an array.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'type' => $this->type,
            'api_key' => $this->publicKey(),
            'payment_mode' => $this->settings ? $this->settingsManipulation($this->settings, 'payment_mode') : null,
        ];
    }

    private function publicKey(): ?string
    {
        $key = $this->settingsManipulation($this->settings, 'api_key');
        if (! is_string($key)) return null;
        return match ($this->type) {
            'paypal' => $key,
            'stripe' => preg_match('/^pk_(test|live)_/', $key) ? $key : null,
            'paystack' => preg_match('/^pk_(test|live)_/', $key) ? $key : null,
            'razorpay' => preg_match('/^rzp_(test|live)_/', $key) ? $key : null,
            default => null,
        };
    }

    private function settingsManipulation($settings, $apiKey = null)
    {
        return $settings->where('name', $apiKey)->first()->value ?? null;
    }
}
