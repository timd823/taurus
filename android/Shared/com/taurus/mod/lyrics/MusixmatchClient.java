package com.taurus.mod.lyrics;

import com.taurus.mod.json.Json;
import com.taurus.mod.net.Http;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Lyrics from Musixmatch, ported from Taurus iOS (Shared/LyricsSources/Musixmatch.m). It is the catalog
 * Spotify licenses, and for part of it Musixmatch has the time of every word (richsync). The token is an
 * anonymous one asked for as Musixmatch's app, so Musixmatch learns the track id and nothing of the
 * Spotify account. It matches by Spotify's own track id, so it never guesses at a title.
 */
public final class MusixmatchClient {
    private static final String API = "https://apic-appmobile.musixmatch.com/ws/1.1/";
    private static final String APP_ID = "mac-ios-v2.0";
    private static final int TIMEOUT_MS = 5000;
    // After Musixmatch refused a token (a captcha, typically) it is not asked again for this long.
    private static final long TOKEN_PAUSE_MS = 10 * 60 * 1000;
    // A pause this long between two word-timed lines gets a ♪ line, so the last one is not held.
    private static final long BREAK_MS = 3000;

    /** Where the token is kept between launches; set by LyricsSources. */
    static volatile File tokenFile;
    private static String token;
    private static long refusedAt;

    private MusixmatchClient() {}

    /** The lyrics of a Spotify track by its id (the part after spotify:track:), or null. */
    public static synchronized Lyrics fetch(String spotifyTrackId) {
        if (spotifyTrackId == null || spotifyTrackId.isEmpty()) return null;
        for (int attempt = 0; attempt < 2; attempt++) {
            String t = token();
            if (t == null) return null;
            Map<String, String> q = new LinkedHashMap<String, String>();
            q.put("usertoken", t);
            q.put("namespace", "lyrics_richsynched");
            q.put("subtitle_format", "mxm");
            q.put("optional_calls", "track.richsync");
            q.put("richsync_compact_type", "words");
            q.put("track_spotify_id", spotifyTrackId);
            Object message = call("macro.subtitles.get", q);
            long status = Json.num(message, 0, "header", "status_code");
            if (status == 401 && attempt == 0) {
                forgetToken();
                continue;
            }
            Object calls = Json.at(message, "body", "macro_calls");
            if (status != 200 || !(calls instanceof Map)) return null;
            return fromCalls(calls);
        }
        return null;
    }

    static Lyrics fromCalls(Object calls) {
        if (truthy(Json.at(calls, "matcher.track.get", "message", "body", "track", "instrumental"))) return null;
        Object richsync = Json.at(calls, "track.richsync.get", "message", "body", "richsync");
        if (richsync != null && !truthy(Json.at(richsync, "restricted"))) {
            Lyrics l = fromRichsync(Json.tryParse(Json.str(richsync, "richsync_body")));
            if (l != null) return l;
        }
        Object list = Json.at(calls, "track.subtitles.get", "message", "body", "subtitle_list");
        Object subtitle = Json.at(list, "0", "subtitle");
        if (subtitle != null && !truthy(Json.at(subtitle, "restricted"))) {
            Lyrics l = fromSubtitles(Json.tryParse(Json.str(subtitle, "subtitle_body")));
            if (l != null) return l;
        }
        Object plain = Json.at(calls, "track.lyrics.get", "message", "body", "lyrics");
        if (plain != null && !truthy(Json.at(plain, "restricted"))) return fromPlain(Json.str(plain, "lyrics_body"));
        return null;
    }

    // [{ "ts": 27.16, "te": 28.25, "x": "I've been tryna call", "l": [{ "c": "I've", "o": 0.03 }, { "c": " ", "o": 0.41 }, ...] }]
    // o is from the line's start. A space entry ends the word before it; everything between two spaces is one word.
    static Lyrics fromRichsync(Object body) {
        if (!(body instanceof List)) return null;
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (Object entry : (List<?>) body) {
            long start = ms(Json.at(entry, "ts"));
            long end = ms(Json.at(entry, "te"));
            List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
            boolean open = false;
            boolean spaced = true;
            for (Object part : Json.list(entry, "l")) {
                String text = Json.str(part, "c");
                if (text == null) continue;
                long at = start + ms(Json.at(part, "o"));
                String trimmed = text.trim();
                int last = words.size() - 1;
                if (trimmed.isEmpty()) {
                    if (last >= 0) words.set(last, withEnd(words.get(last), Math.max(at, words.get(last).start)));
                    open = false;
                    spaced = true;
                    continue;
                }
                if (open && last >= 0 && !Lyrics.unspaced(trimmed)) {
                    Lyrics.Word w = words.get(last);
                    words.set(last, new Lyrics.Word(w.start, w.end, w.text + trimmed, w.joined));
                    continue;
                }
                if (last >= 0) words.set(last, withEnd(words.get(last), Math.max(at, words.get(last).start)));
                words.add(new Lyrics.Word(at, Math.max(end, at), trimmed, !spaced));
                open = !Lyrics.unspaced(trimmed);
                spaced = false;
            }
            if (words.isEmpty()) continue;
            long lineEnd = Math.max(end, words.get(words.size() - 1).end);
            if (!lines.isEmpty() && start - lines.get(lines.size() - 1).end >= BREAK_MS) {
                long breakAt = lines.get(lines.size() - 1).end;
                lines.add(new Lyrics.Line(breakAt, start, "♪", null));
            }
            lines.add(new Lyrics.Line(start, lineEnd, Lyrics.wordsText(words), words));
        }
        return lines.isEmpty() ? null : new Lyrics(lines, true, true, "musixmatch", "Musixmatch");
    }

    // [{ "text": "Yeah, yeah", "time": { "total": 3.32 } }, ..., { "text": "", "time": { "total": 241.15 } }]
    // An empty text is a break, and the last one marks the end.
    static Lyrics fromSubtitles(Object body) {
        if (!(body instanceof List) || ((List<?>) body).isEmpty()) return null;
        List<?> raw = (List<?>) body;
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (int i = 0; i + 1 < raw.size(); i++) {
            String text = Json.str(raw.get(i), "text");
            long start = ms(Json.at(raw.get(i), "time", "total"));
            long end = ms(Json.at(raw.get(i + 1), "time", "total"));
            lines.add(new Lyrics.Line(start, Math.max(end, start), text == null || text.isEmpty() ? "♪" : text, null));
        }
        if (raw.size() == 1) {
            String text = Json.str(raw.get(0), "text");
            long start = ms(Json.at(raw.get(0), "time", "total"));
            if (text != null && !text.isEmpty()) lines.add(new Lyrics.Line(start, start + 5000, text, null));
        }
        return lines.isEmpty() ? null : new Lyrics(lines, true, false, "musixmatch", "Musixmatch");
    }

    static Lyrics fromPlain(String body) {
        if (body == null || body.trim().isEmpty()) return null;
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (String l : body.split("\n")) lines.add(new Lyrics.Line(0, 0, l.isEmpty() ? "♪" : l, null));
        return new Lyrics(lines, false, false, "musixmatch", "Musixmatch");
    }

    private static Lyrics.Word withEnd(Lyrics.Word w, long end) {
        return new Lyrics.Word(w.start, end, w.text, w.joined);
    }

    private static boolean truthy(Object v) {
        if (v instanceof Boolean) return (Boolean) v;
        if (v instanceof Double) return (Double) v != 0;
        return false;
    }

    private static long ms(Object seconds) {
        if (seconds instanceof Double) return Math.round((Double) seconds * 1000);
        if (seconds instanceof String) {
            try {
                return Math.round(Double.parseDouble((String) seconds) * 1000);
            } catch (NumberFormatException e) {
                return 0;
            }
        }
        return 0;
    }

    // --- the API -------------------------------------------------------------------------------

    private static Object call(String method, Map<String, String> query) {
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("format", "json");
        q.put("app_id", APP_ID);
        q.putAll(query);
        Map<String, String> headers = new HashMap<String, String>();
        headers.put("Accept", "application/json");
        headers.put("x-mxm-app-version", "10.1.1");
        headers.put("X-User-Agent", "Musixmatch/2025120901 CFNetwork/3860.300.31 Darwin/25.2.0");
        String body = Http.get(API + method + "?" + Http.query(q), headers, TIMEOUT_MS);
        return Json.at(Json.tryParse(body), "message");
    }

    private static String token() {
        if (token != null) return token;
        File f = tokenFile;
        if (f != null && f.exists()) {
            try {
                FileInputStream in = new FileInputStream(f);
                byte[] b = new byte[(int) Math.min(f.length(), 4096)];
                int n = in.read(b);
                in.close();
                if (n > 0) token = new String(b, 0, n, "UTF-8").trim();
                if (token != null && !token.isEmpty()) return token;
            } catch (Exception ignored) {
                // asked for afresh
            }
        }
        if (System.currentTimeMillis() - refusedAt < TOKEN_PAUSE_MS) return null;
        String fresh = Json.str(call("token.get", new HashMap<String, String>()), "body", "user_token");
        if (fresh == null || fresh.isEmpty() || fresh.equals("UpgradeRequired")) {
            refusedAt = System.currentTimeMillis();
            return null;
        }
        token = fresh;
        if (f != null) {
            try {
                File dir = f.getParentFile();
                if (dir != null) dir.mkdirs();
                FileOutputStream out = new FileOutputStream(f);
                out.write(fresh.getBytes("UTF-8"));
                out.close();
            } catch (Exception ignored) {
                // kept in memory for this launch
            }
        }
        return token;
    }

    private static void forgetToken() {
        token = null;
        File f = tokenFile;
        if (f != null) f.delete();
    }
}
