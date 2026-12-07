package com.taurus.mod.lyrics;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A song's cover for the pages Taurus draws itself: the track metadata's image ("spotify:image:<id>",
 * served by Spotify's image CDN at i.scdn.co/image/<id>) fetched on a thread of its own, kept for the
 * last few songs, and its colours for the backgrounds that are made of them.
 */
public final class Artwork {
    public interface Loaded {
        void onArtwork(String image, Bitmap cover);
    }

    private static final String TAG = "Taurus";
    private static final String CDN = "https://i.scdn.co/image/";
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final Map<String, Bitmap> kept = new LinkedHashMap<String, Bitmap>();

    private Artwork() {}

    static String url(String image) {
        if (image == null || image.isEmpty()) return null;
        if (image.startsWith("spotify:image:")) return CDN + image.substring("spotify:image:".length());
        if (image.startsWith("https://") || image.startsWith("http://")) return image;
        return null;
    }

    /** The cover now if it is kept, else null and `loaded` on the main thread once fetched (null if it failed). */
    public static Bitmap get(String image, Loaded loaded) {
        if (image == null) return null;
        synchronized (kept) {
            Bitmap b = kept.get(image);
            if (b != null) return b;
        }
        new Fetch(image, loaded).start();
        return null;
    }

    private static final class Fetch extends Thread {
        private final String image;
        private final Loaded loaded;

        Fetch(String image, Loaded loaded) {
            super("taurus-artwork");
            this.image = image;
            this.loaded = loaded;
        }

        @Override
        public void run() {
            Bitmap b = null;
            try {
                String u = url(image);
                if (u != null) {
                    HttpURLConnection c = (HttpURLConnection) new URL(u).openConnection();
                    c.setConnectTimeout(8000);
                    c.setReadTimeout(10000);
                    InputStream in = c.getInputStream();
                    ByteArrayOutputStream out = new ByteArrayOutputStream();
                    byte[] buf = new byte[16384];
                    int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    in.close();
                    byte[] bytes = out.toByteArray();
                    b = BitmapFactory.decodeByteArray(bytes, 0, bytes.length);
                    if (b != null && b.getWidth() > 640) b = Bitmap.createScaledBitmap(b, 640, Math.max(1, b.getHeight() * 640 / b.getWidth()), true);
                }
            } catch (Throwable t) {
                Log.w(TAG, "artwork: " + t);
            }
            if (b != null) {
                synchronized (kept) {
                    kept.remove(image);
                    kept.put(image, b);
                    while (kept.size() > 4) kept.remove(kept.keySet().iterator().next());
                }
            }
            if (loaded != null) MAIN.post(new Deliver(loaded, image, b));
        }
    }

    private static final class Deliver implements Runnable {
        private final Loaded loaded;
        private final String image;
        private final Bitmap cover;

        Deliver(Loaded loaded, String image, Bitmap cover) {
            this.loaded = loaded;
            this.image = image;
            this.cover = cover;
        }

        @Override
        public void run() {
            try {
                loaded.onArtwork(image, cover);
            } catch (Throwable t) {
                Log.w(TAG, "artwork: deliver", t);
            }
        }
    }

    /** The cover shrunk to size×size: scaled up again with filtering it is the cover deeply blurred. */
    static Bitmap tiny(Bitmap cover, int size) {
        return Bitmap.createScaledBitmap(cover, size, size, true);
    }

    /**
     * Three colours of the cover, top left, centre and bottom right of it, darkened enough for white
     * lines to read on: what the Colors background runs between.
     */
    static int[] colors(Bitmap cover) {
        Bitmap t = Bitmap.createScaledBitmap(cover, 3, 3, true);
        return new int[] {darken(t.getPixel(0, 0)), darken(t.getPixel(1, 1)), darken(t.getPixel(2, 2))};
    }

    static int darken(int c) {
        float[] hsv = new float[3];
        Color.colorToHSV(c, hsv);
        hsv[2] = Math.min(hsv[2], 0.55f);
        hsv[1] = Math.min(1f, hsv[1] * 1.1f);
        return Color.HSVToColor(hsv);
    }
}
