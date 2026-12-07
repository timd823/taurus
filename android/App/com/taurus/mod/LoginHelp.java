package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.Application;
import android.os.Bundle;
import android.util.Log;

/**
 * "Continue with Google" cannot work in Taurus: Spotify signs in with Google through Google Play
 * services (GoogleSignInOptions with Spotify's server client id), and Play services
 * hands a sign-in only to the app whose signing certificate is registered with that client, Spotify's
 * own. A modded APK is signed with another key, so Play services answers DEVELOPER_ERROR and Spotify
 * shows "Something went wrong". Nothing inside the app can change what Play services checks.
 *
 * What does work is signing in with the account's email: Spotify mails a code or a login link
 * (email_otp / continue_with_passwordless in this build), which needs no Google. So when Google's sign-in
 * screen (SignInHubActivity) or the Credential Manager's (HiddenActivity) has been opened, the next
 * Spotify screen to come back explains that once.
 */
final class LoginHelp {
    private static final String TAG = "Taurus";
    private static volatile boolean googleTried;

    private LoginHelp() {}

    static void install(Application app) {
        app.registerActivityLifecycleCallbacks(new Callbacks());
    }

    private static boolean isGoogleSignIn(Activity a) {
        String name = a.getClass().getName();
        return name.startsWith("com.google.android.gms.auth.api.signin.")
                || name.startsWith("androidx.credentials.playservices.");
    }

    private static final class Callbacks implements Application.ActivityLifecycleCallbacks {
        @Override public void onActivityStarted(Activity a) {}
        @Override public void onActivityPaused(Activity a) {}
        @Override public void onActivityStopped(Activity a) {}
        @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
        @Override public void onActivityDestroyed(Activity a) {}

        @Override
        public void onActivityCreated(Activity a, Bundle b) {
            try {
                if (isGoogleSignIn(a)) {
                    googleTried = true;
                    Log.i(TAG, "login help: Google sign-in opened (" + a.getClass().getName() + ")");
                }
            } catch (Throwable t) {
                CrashGuard.caught("login help", t);
            }
        }

        @Override
        public void onActivityResumed(Activity a) {
            try {
                if (!googleTried || isGoogleSignIn(a) || a instanceof SettingsActivity) return;
                googleTried = false;
                show(a);
            } catch (Throwable t) {
                CrashGuard.caught("login help: dialog", t);
            }
        }
    }

    private static void show(Activity a) {
        if (a.isFinishing()) return;
        Ui.dialog(a)
                .setTitle("Google login doesn't work in Taurus")
                .setMessage("Google only signs in the original Spotify app: it checks the app's signature, "
                        + "which a modded app can't carry. Your account works all the same:\n\n"
                        + "1. Go back to the login screen and choose \"Continue with email\".\n"
                        + "2. Type the Gmail address of your Google account.\n"
                        + "3. Spotify emails you a code (\"Enter the code we emailed you\"); if it asks for a "
                        + "password instead, choose \"Email a login link\" and open the link on this phone.\n\n"
                        + "You stay logged in afterwards; this is only needed once.\n\n"
                        + "Or give your Google account a Spotify password once (Spotify's \"Set device password\" page, "
                        + "logged in with Google in the browser) and log in here with your Gmail address and that password.")
                .setPositiveButton("OK", null)
                .setNeutralButton("Set a password", new OpenPasswordPage(a))
                .show();
    }

    /** Spotify's page that gives an account made with Google or Facebook a password for devices. */
    static final String PASSWORD_PAGE = "https://www.spotify.com/account/set-device-password/";

    private static final class OpenPasswordPage implements android.content.DialogInterface.OnClickListener {
        private final Activity activity;

        OpenPasswordPage(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(android.content.DialogInterface d, int which) {
            try {
                activity.startActivity(new android.content.Intent(android.content.Intent.ACTION_VIEW,
                        android.net.Uri.parse(PASSWORD_PAGE)));
            } catch (Throwable t) {
                CrashGuard.caught("login help: password page", t);
            }
        }
    }
}
