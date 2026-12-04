package com.taurus.mod.lyrics;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.Collections;
import java.util.List;

public final class LrcLibClient {
    private static final String BASE = "https://lrclib.net/api/get";

    private LrcLibClient() {}

    // Blocking: call off the main thread. Empty list means "no synced lyrics available".
    public static List<LyricLine> fetchSynced(String artist, String title, String album, long durationSec) {
        try {
            String url = BASE + "?artist_name=" + enc(artist) + "&track_name=" + enc(title)
                    + (album != null && !album.isEmpty() ? "&album_name=" + enc(album) : "")
                    + (durationSec > 0 ? "&duration=" + durationSec : "");
            String body = httpGet(url);
            if (body == null) return Collections.<LyricLine>emptyList();
            if (MiniJson.getBoolean(body, "instrumental")) return Collections.<LyricLine>emptyList();
            return LrcParser.parse(MiniJson.getString(body, "syncedLyrics"));
        } catch (IOException e) {
            return Collections.<LyricLine>emptyList();
        }
    }

    private static String enc(String s) throws IOException {
        return URLEncoder.encode(s == null ? "" : s, "UTF-8");
    }

    private static String httpGet(String url) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(5000);
        c.setReadTimeout(8000);
        c.setRequestProperty("User-Agent", "Taurus-Android");
        try {
            if (c.getResponseCode() != 200) return null;
            InputStream in = c.getInputStream();
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            return new String(out.toByteArray(), "UTF-8");
        } finally {
            c.disconnect();
        }
    }
}
