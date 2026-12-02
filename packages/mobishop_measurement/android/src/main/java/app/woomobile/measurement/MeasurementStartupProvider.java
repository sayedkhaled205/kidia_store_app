package app.woomobile.measurement;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import com.google.firebase.FirebaseApp;
import com.google.firebase.analytics.FirebaseAnalytics;
import com.google.firebase.perf.FirebasePerformance;

/** Reset a prior process's collection settings before Flutter starts. */
public final class MeasurementStartupProvider extends ContentProvider {
    @Override public boolean onCreate() {
        // Never create a default project from another service's credentials.
        try { FirebaseApp.getInstance(); }
        catch (IllegalStateException missingDefault) { return true; }
        try { FirebaseAnalytics.getInstance(getContext()).setAnalyticsCollectionEnabled(false); }
        catch (Exception ignored) { /* Continue independently with the other provider. */ }
        try { FirebasePerformance.getInstance().setPerformanceCollectionEnabled(false); }
        catch (Exception ignored) { /* Optional collection must not break app startup. */ }
        return true;
    }
    @Override public Cursor query(Uri uri, String[] projection, String selection, String[] args, String order) { return null; }
    @Override public String getType(Uri uri) { return null; }
    @Override public Uri insert(Uri uri, ContentValues values) { return null; }
    @Override public int delete(Uri uri, String selection, String[] args) { return 0; }
    @Override public int update(Uri uri, ContentValues values, String selection, String[] args) { return 0; }
}
