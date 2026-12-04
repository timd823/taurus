package com.taurus.mod;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import com.taurus.mod.json.Json;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Map;
import java.util.TreeMap;

/**
 * Backup, restore and reset of Mod Settings. Everything the mod stores in its settings goes into one
 * JSON file the user saves where they like (it survives the uninstall a new signing key forces). The
 * listening stats' play log is a file of its own and stays out, as on iOS, and so does the Gemini key
 * (LyricsPage.SECRET_PREFS), as iOS keeps it in the Keychain.
 */
final class Backup {
    static final int REQUEST_SAVE = 51;
    static final int REQUEST_OPEN = 52;
    // Bookkeeping, not settings: not carried across.
    private static final String[] SKIP = {"update_checked_at", "update_latest_commit", "update_latest_date"};

    private Backup() {}

    static void pickSaveTarget(Activity a) {
        Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("application/json");
        i.putExtra(Intent.EXTRA_TITLE, "taurus-settings.json");
        a.startActivityForResult(i, REQUEST_SAVE);
    }

    static void pickBackup(Activity a) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("*/*");
        a.startActivityForResult(i, REQUEST_OPEN);
    }

    static String toJson(Context c) {
        Map<String, ?> all = new TreeMap<String, Object>(prefs(c).getAll());
        StringBuilder sb = new StringBuilder("{\n  \"taurus\": 1");
        for (Map.Entry<String, ?> e : all.entrySet()) {
            if (skipped(e.getKey())) continue;
            Object v = e.getValue();
            String value;
            if (v instanceof Boolean || v instanceof Integer || v instanceof Long) {
                value = String.valueOf(v);
            } else if (v instanceof String) {
                value = Json.quote((String) v);
            } else {
                continue;   // floats and string sets: the mod stores none
            }
            sb.append(",\n  ").append(Json.quote(e.getKey())).append(": ").append(value);
        }
        return sb.append("\n}\n").toString();
    }

    static void save(Context c, Uri target) throws Exception {
        OutputStream out = c.getContentResolver().openOutputStream(target);
        if (out == null) throw new IllegalStateException("cannot write there");
        out.write(toJson(c).getBytes("UTF-8"));
        out.close();
    }

    /** Answers how many settings were restored; throws when the file is not a Taurus backup. */
    static int restore(Context c, Uri source) throws Exception {
        InputStream in = c.getContentResolver().openInputStream(source);
        if (in == null) throw new IllegalStateException("cannot read that file");
        ByteArrayOutputStream buf = new ByteArrayOutputStream();
        byte[] b = new byte[8192];
        int n;
        while ((n = in.read(b)) > 0 && buf.size() < 4 * 1024 * 1024) buf.write(b, 0, n);
        in.close();
        Object root = Json.tryParse(new String(buf.toByteArray(), "UTF-8"));
        if (!(root instanceof Map) || !((Map<?, ?>) root).containsKey("taurus")) {
            throw new IllegalArgumentException("not a Taurus settings backup");
        }
        SharedPreferences.Editor ed = prefs(c).edit();
        int count = 0;
        for (Map.Entry<?, ?> e : ((Map<?, ?>) root).entrySet()) {
            String key = String.valueOf(e.getKey());
            Object v = e.getValue();
            if (key.equals("taurus") || skipped(key)) continue;
            if (v instanceof Boolean) {
                ed.putBoolean(key, (Boolean) v);
            } else if (v instanceof Double) {
                double d = (Double) v;
                if (d >= Integer.MIN_VALUE && d <= Integer.MAX_VALUE) {
                    ed.putInt(key, (int) d);
                } else {
                    ed.putLong(key, (long) d);
                }
            } else if (v instanceof String) {
                ed.putString(key, (String) v);
            } else {
                continue;
            }
            count++;
        }
        ed.apply();
        return count;
    }

    static void reset(Context c) {
        prefs(c).edit().clear().apply();
    }

    private static boolean skipped(String key) {
        for (String s : SKIP) if (s.equals(key)) return true;
        return false;
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
    }
}
