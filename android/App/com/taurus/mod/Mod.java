package com.taurus.mod;

import android.content.Context;
import android.content.SharedPreferences;

public final class Mod {
    public static final String PREFS = "taurus_mod_prefs";
    public static final String KEY_AD_BLOCK = "ad_block";
    public static final String KEY_PRIVACY = "privacy";

    private static Context appContext;
    private static boolean adBlockEnabled = true;
    private static boolean privacyEnabled = true;

    private Mod() {}

    public static void init(Context context) {
        appContext = context.getApplicationContext();
        SharedPreferences prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        adBlockEnabled = prefs.getBoolean(KEY_AD_BLOCK, true);
        privacyEnabled = prefs.getBoolean(KEY_PRIVACY, true);
    }

    public static Context getContext() {
        return appContext;
    }

    public static boolean isAdBlockEnabled() {
        return adBlockEnabled;
    }

    public static boolean isPrivacyEnabled() {
        return privacyEnabled;
    }
}
