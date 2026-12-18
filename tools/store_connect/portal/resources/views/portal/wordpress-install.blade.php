@extends('portal.layout')
@section('title', 'Connect WooCommerce · WooMobile')
@section('body')
<main style="max-width:680px;margin:5vh auto;padding:20px">
    <a href="{{ route('portal.stores.index', ['store' => $store->public_id]) }}">← My stores</a>
    <section class="panel" style="margin-top:20px;padding:clamp(18px,4vw,36px)">
        <span class="eyebrow">WOOCOMMERCE · {{ $store->domain }}</span>
        <h1>Connect your store</h1>
        @if ($errors->any())
            <p role="alert" style="background:#fff4e3;padding:14px;border-radius:12px">{{ $errors->first() }}</p>
        @endif
        <ol style="line-height:1.6;padding-inline-start:24px">
            <li>Download <strong>Mobile App Connector</strong>. Keep the ZIP file as it is.</li>
            <li>Sign in on your WordPress site as an administrator. Choose <strong>Upload Plugin</strong>, select the ZIP, then <strong>Install Now</strong> and <strong>Activate Plugin</strong>.</li>
            <li>Return to WooMobile and select <strong>Connect Now</strong>. Approve access in WordPress to finish.</li>
        </ol>
        <div style="display:flex;flex-wrap:wrap;gap:10px">
            <a class="secondary-button" id="connector-download" download="mobi2app-connector-1.46.150.zip" href="/downloads/wordpress/mobi2app-connector-1.46.150.zip">Download ZIP</a>
            <a class="secondary-button" id="connector-upload" rel="noreferrer" href="{{ rtrim($store->site_url, '/') }}/wp-admin/plugin-install.php?tab=upload">Open WordPress upload ↗</a>
        </div>
        <p style="margin-top:22px">Already activated the plugin? You can continue without reinstalling.</p>
        <a class="primary-button" id="connector-approve" href="{{ route('portal.stores.connect', ['store' => $store, 'step' => 'approve']) }}">Connect Now →</a>
        <details style="margin-top:20px;line-height:1.6">
            <summary>خطوات الربط بالعربي</summary>
            <p dir="rtl" lang="ar">نزّل الإضافة وسيب الملف مضغوط. ادخل لوحة تحكم موقعك بحساب مدير، واختار إضافات ثم أضف إضافة جديدة ثم رفع إضافة. اختار الملف وثبّته وفعّله. ارجع لصفحة المتاجر واضغط على ربط المتجر ووافق على الطلب في ووردبريس. لو الإضافة مفعّلة بالفعل، اضغط على ربط المتجر مباشرة.</p>
        </details>
        <p role="status" id="handoff-status" aria-live="polite"></p>
    </section>
</main>
@if ($automatic)
<script>
(() => {
    const status = document.getElementById('handoff-status');
    const download = document.getElementById('connector-download');
    const upload = document.getElementById('connector-upload');
    // Don't repeat the handoff when returning from the WordPress login page.
    if (history.state?.wooHandedOff || performance.getEntriesByType('navigation')[0]?.type === 'back_forward') return;
    history.replaceState({ ...history.state, wooHandedOff: true }, '', location.href);
    status.textContent = 'Starting the download and opening WordPress. Use the links above if your browser blocks either step.';
    let pending = setTimeout(() => location.assign(upload.href), 2200);
    const stop = () => { clearTimeout(pending); status.textContent = ''; };
    window.addEventListener('pagehide', stop, {once:true});
    download.click();
    document.addEventListener('click', stop, {once:true,capture:true});
})();
</script>
@endif
@endsection
