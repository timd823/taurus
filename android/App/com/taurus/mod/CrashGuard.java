package com.taurus.mod;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import java.io.File;
import java.io.FileOutputStream;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * Keeps an error in the mod's own code from taking Spotify down, and writes down every crash so the
 * next launch can offer to report it (CrashReport).
 *
 * - The main thread runs its message loop inside this guard. An exception whose stack passes through
 *   com.taurus.mod (other than this class) is written down as "caught" and the loop goes on; anything
 *   else is Spotify's own and is rethrown, so Spotify crashes exactly as it would without the mod.
 * - Any other thread: an exception of the mod's ends that thread only; Spotify's go to the handler that
 *   was there before (the system's, which ends the process).
 * - Every crash that ends the process, the mod's or Spotify's, is kept in files/taurus/crash/pending.txt
 *   until the next launch has shown it.
 *
 * Installed first thing in Mod.init. No anonymous classes (d8 in this toolchain cannot take them).
 */
public final class CrashGuard implements Thread.UncaughtExceptionHandler, Runnable {
    private static final String TAG = "Taurus";
    static final String PENDING = "pending.txt";
    static final String CAUGHT = "caught.txt";
    // More caught errors than this in the window and the guard steps aside: an error repeating every
    // frame would otherwise leave Spotify running but unusable.
    private static final int MOST_CAUGHT = 8;
    private static final long WINDOW_MS = 10_000;
    // The caught-errors file stops growing past this.
    private static final long MOST_CAUGHT_BYTES = 64 * 1024;

    private static Context context;
    private static Thread.UncaughtExceptionHandler previous;
    private static boolean installed;
    private static long windowStart;
    private static int caughtInWindow;
    /** Errors caught since launch, for Mod Settings. */
    public static volatile int caughtThisLaunch;

    private CrashGuard() {}

    public static synchronized void install(Context c) {
        if (installed) return;
        installed = true;
        context = c.getApplicationContext();
        previous = Thread.getDefaultUncaughtExceptionHandler();
        CrashGuard guard = new CrashGuard();
        Thread.setDefaultUncaughtExceptionHandler(guard);
        new Handler(Looper.getMainLooper()).post(guard);
    }

    /** The main thread's loop, run again after every error of the mod's. */
    @Override
    public void run() {
        while (true) {
            try {
                Looper.loop();
                return;
            } catch (Throwable t) {
                if (!keepGoing(t)) throw t;
                write(CAUGHT, report(t, Thread.currentThread(), "caught"), true);
                Log.w(TAG, "Taurus caught an error of its own and kept Spotify running", t);
            }
        }
    }

    @Override
    public void uncaughtException(Thread thread, Throwable t) {
        try {
            boolean main = thread == Looper.getMainLooper().getThread();
            if (!main && isOurs(t)) {
                caughtThisLaunch++;
                write(CAUGHT, report(t, thread, "caught"), true);
                Log.w(TAG, "Taurus caught an error of its own on " + thread.getName(), t);
                return;
            }
            write(PENDING, report(t, thread, "crash"), false);
        } catch (Throwable ignored) {
            // writing the report must never stand in the crash's way
        }
        if (previous != null) {
            previous.uncaughtException(thread, t);
        } else {
            android.os.Process.killProcess(android.os.Process.myPid());
            System.exit(10);
        }
    }

    /** For the mod's own try/catch blocks that want an error kept, without crashing anything. */
    public static void caught(String where, Throwable t) {
        try {
            caughtThisLaunch++;
            Log.w(TAG, where, t);
            if (context != null) write(CAUGHT, report(t, Thread.currentThread(), "caught in " + where), true);
        } catch (Throwable ignored) {
            // nothing more to do
        }
    }

    private static synchronized boolean keepGoing(Throwable t) {
        if (!isOurs(t)) {
            try {
                write(PENDING, report(t, Thread.currentThread(), "crash"), false);
            } catch (Throwable ignored) {
                // the crash goes on regardless
            }
            return false;
        }
        long now = SystemClock.elapsedRealtime();
        if (now - windowStart > WINDOW_MS) {
            windowStart = now;
            caughtInWindow = 0;
        }
        caughtInWindow++;
        caughtThisLaunch++;
        if (caughtInWindow <= MOST_CAUGHT) return true;
        try {
            write(PENDING, report(t, Thread.currentThread(), "crash (the same error kept repeating)"), false);
        } catch (Throwable ignored) {
            // the crash goes on regardless
        }
        return false;
    }

    /** Whether a frame of the mod's own code, other than this guard's, is on the error's stack or its causes'. */
    static boolean isOurs(Throwable t) {
        String self = CrashGuard.class.getName();
        for (Throwable e = t; e != null; e = e.getCause() == e ? null : e.getCause()) {
            for (StackTraceElement frame : e.getStackTrace()) {
                String cls = frame.getClassName();
                if (cls.startsWith("com.taurus.mod.") && !cls.startsWith(self)) return true;
            }
        }
        return false;
    }

    static File folder(Context c) {
        File dir = new File(c.getFilesDir(), "taurus/crash");
        if (!dir.isDirectory()) dir.mkdirs();
        return dir;
    }

    private static void write(String name, String text, boolean append) {
        if (context == null) return;
        File file = new File(folder(context), name);
        if (append && file.length() > MOST_CAUGHT_BYTES) return;
        FileOutputStream out = null;
        try {
            out = new FileOutputStream(file, append);
            out.write(text.getBytes("UTF-8"));
            out.getFD().sync();
        } catch (Throwable ignored) {
            // no room or no folder: nothing to keep
        } finally {
            try {
                if (out != null) out.close();
            } catch (Throwable ignored) {
                // closed or not, there is nothing else to do
            }
        }
    }

    /** What a report says: what, where and on what, then the whole stack. */
    static String report(Throwable t, Thread thread, String kind) {
        StringWriter stack = new StringWriter();
        t.printStackTrace(new PrintWriter(stack));
        StringBuilder b = new StringBuilder();
        b.append("=== ").append(kind).append(" · ")
                .append(new SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.US).format(new Date())).append('\n');
        b.append("Fingerprint: ").append(fingerprint(t)).append('\n');
        b.append("Taurus: ").append(BuildInfo.VERSION).append(" (").append(UpdateCheck.ownBuild()).append(")\n");
        b.append("Spotify: ").append(spotifyVersion()).append('\n');
        b.append("Android: ").append(Build.VERSION.RELEASE).append(" (API ").append(Build.VERSION.SDK_INT).append("), ")
                .append(Build.MANUFACTURER).append(' ').append(Build.MODEL).append('\n');
        b.append("Look: ").append(Mod.redesigned ? "Redesigned" : "Native").append('\n');
        b.append("Thread: ").append(thread == null ? "?" : thread.getName()).append('\n');
        b.append("Mod code on the stack: ").append(isOurs(t) ? "yes" : "no").append("\n\n");
        b.append(stack).append('\n');
        return b.toString();
    }

    /** A short name for one kind of error: its class and the first frame of the mod's (else the first frame). */
    static String fingerprint(Throwable t) {
        Throwable root = t;
        while (root.getCause() != null && root.getCause() != root) root = root.getCause();
        StackTraceElement where = null;
        for (Throwable e = t; e != null && where == null; e = e.getCause() == e ? null : e.getCause()) {
            for (StackTraceElement frame : e.getStackTrace()) {
                if (frame.getClassName().startsWith("com.taurus.mod.") && !frame.getClassName().startsWith(CrashGuard.class.getName())) {
                    where = frame;
                    break;
                }
            }
        }
        if (where == null && root.getStackTrace().length > 0) where = root.getStackTrace()[0];
        String cls = root.getClass().getName();
        cls = cls.substring(cls.lastIndexOf('.') + 1);
        if (where == null) return cls;
        String in = where.getClassName();
        in = in.substring(in.lastIndexOf('.') + 1);
        return cls + " in " + in + "." + where.getMethodName() + ":" + where.getLineNumber();
    }

    static String spotifyVersion() {
        try {
            PackageInfo info = context.getPackageManager().getPackageInfo(context.getPackageName(), 0);
            return info.versionName;
        } catch (Throwable t) {
            return "?";
        }
    }
}
