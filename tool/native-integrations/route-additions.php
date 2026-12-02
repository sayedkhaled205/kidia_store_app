<?php
// POST belongs in fresh routes/web.php: authenticated and protected by CSRF.
Route::post('/account/integrations/{store}/measurement', [\App\Http\Controllers\Portal\AppMeasurementController::class, 'update'])
    ->middleware(['auth', 'throttle:30,1'])->name('portal.integrations.measurement');
// GET belongs at top level in fresh routes/woomobile.php (API middleware,
// no session), outside existing license/auth/push and v1 groups.
Route::get('/v1/app-integrations/{store}', [\App\Http\Controllers\Portal\AppMeasurementController::class, 'config'])
    ->middleware('throttle:120,1,app-measurement')->name('api.app-integrations.config');
