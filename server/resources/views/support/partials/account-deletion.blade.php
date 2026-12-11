<section id="delete-account" aria-label="Delete your صلاح الدين account or data" tabindex="-1">
    @foreach (['en' => 'English', 'fr' => 'Français', 'ar' => 'العربية', 'bn' => 'বাংলা', 'hi' => 'हिन्दी', 'es' => 'Español'] as $language => $languageName)
        @php($deletion = trans('account_deletion', [], $language))
        <details id="delete-account-{{ $language }}" lang="{{ $language }}" dir="{{ $language === 'ar' ? 'rtl' : 'ltr' }}" @if ($language === 'en') open @endif>
            <summary><strong>{{ $languageName }} — {{ $deletion['title'] }}</strong></summary>
            <p>{{ $deletion['request'] }}</p>
            <!--email_off-->
            <p><a href="mailto:{{ config('mail.from.address') }}?subject={{ rawurlencode($deletion['subject']) }}">{{ $deletion['link'] }} — <bdi>{{ config('mail.from.address') }}</bdi></a></p>
            <!--/email_off-->
            @foreach (['data_only', 'verification', 'scope'] as $paragraph)
                <p>{{ $deletion[$paragraph] }}</p>
            @endforeach
        </details>
    @endforeach
</section>
