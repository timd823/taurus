package com.taurus.mod.lyrics;

import com.taurus.mod.json.Json;
import com.taurus.mod.net.Http;
import java.text.Normalizer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * What Genius's annotations say about a song's lines, as the iOS side's Meanings.m: the song found by its
 * bare title and first artist on Genius's public search, its referents read page by page (no key). The
 * iOS redesign hangs them on the karaoke lines; here Mod Settings > Meanings lists them in the song's order.
 * Blocking: call it off the main thread.
 */
public final class Meanings {
    static final String SEARCH = "https://genius.com/api/search/song";
    static final String REFERENTS = "https://genius.com/api/referents";
    static final int MOST_PAGES = 5;
    static final int PER_PAGE = 50;

    public static final int BY_ARTIST = 0;
    public static final int BY_EDITORS = 1;
    public static final int BY_COMMUNITY = 2;

    private static final Map<String, List<Meaning>> kept = new HashMap<String, List<Meaning>>();

    private Meanings() {}

    public static final class Meaning {
        public String fragment;
        public String body;
        public int author;
        public String url;
    }

    /** Every meaning Genius has for the song, in the song's order; empty for none or no answer. */
    public static List<Meaning> of(String uri, String title, String artist) {
        synchronized (kept) {
            List<Meaning> hit = kept.get(uri);
            if (hit != null) return hit;
        }
        if (title == null || title.isEmpty() || artist == null || artist.isEmpty()) return new ArrayList<Meaning>();
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("q", bareTitle(title) + " " + artist);
        q.put("per_page", "10");
        String search = Http.get(SEARCH + "?" + Http.query(q), headers(), 10000);
        if (search == null) return new ArrayList<Meaning>();
        String song = songIn(Json.tryParse(search), title, artist);
        List<Meaning> meanings = new ArrayList<Meaning>();
        for (int page = 1; song != null && page <= MOST_PAGES; page++) {
            Map<String, String> r = new LinkedHashMap<String, String>();
            r.put("song_id", song);
            r.put("text_format", "plain");
            r.put("per_page", String.valueOf(PER_PAGE));
            r.put("page", String.valueOf(page));
            Object root = Json.tryParse(Http.get(REFERENTS + "?" + Http.query(r), headers(), 10000));
            if (root == null) break;
            addMeanings(root, meanings);
            if (!(Json.at(root, "response", "next_page") instanceof Double)) break;
        }
        synchronized (kept) {
            kept.put(uri, meanings);
        }
        return meanings;
    }

    static Map<String, String> headers() {
        Map<String, String> h = new HashMap<String, String>();
        h.put("User-Agent", "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36");
        h.put("Accept", "application/json");
        return h;
    }

    /** Lower case, no accents, no apostrophes, single spaces between letters and digits. */
    public static String folded(String text) {
        String plain = Normalizer.normalize(text == null ? "" : text, Normalizer.Form.NFKD).toLowerCase(Locale.ROOT);
        StringBuilder out = new StringBuilder(plain.length());
        boolean space = false;
        for (int i = 0; i < plain.length(); ) {
            int c = plain.codePointAt(i);
            i += Character.charCount(c);
            if (c == '\'' || c == 0x2019 || c == 0x2018 || c == '`') continue;
            if (Character.getType(c) == Character.NON_SPACING_MARK) continue;
            if (Character.isLetterOrDigit(c)) {
                if (space && out.length() > 0) out.append(' ');
                space = false;
                out.appendCodePoint(c);
            } else {
                space = true;
            }
        }
        return out.toString();
    }

    /** "Song (feat. X) - Remastered 2011" as Genius titles it: "Song". */
    public static String bareTitle(String title) {
        String bare = title == null ? "" : title;
        int dash = bare.indexOf(" - ");
        if (dash >= 0) bare = bare.substring(0, dash);
        return bare.replaceAll("\\s*[\\(\\[][^\\)\\]]*[\\)\\]]", "").trim();
    }

    /** The id of the search hit with this very title by this artist, or null. */
    public static String songIn(Object search, String title, String artist) {
        String wantTitle = folded(bareTitle(title));
        String wantArtist = folded(artist.split(", ")[0]);
        for (Object section : Json.list(search, "response", "sections")) {
            for (Object hit : Json.list(section, "hits")) {
                Object song = Json.at(hit, "result");
                String id = Json.str(song, "id");
                if (id == null) continue;
                String hitTitle = folded(bareTitle(Json.str(song, "title")));
                String hitArtists = folded(Json.str(song, "artist_names"));
                boolean titled = hitTitle.equals(wantTitle);
                boolean byArtist = !wantArtist.isEmpty() && !hitArtists.isEmpty()
                        && (hitArtists.contains(wantArtist) || wantArtist.contains(hitArtists));
                if (titled && byArtist) return id;
            }
        }
        return null;
    }

    public static void addMeanings(Object root, List<Meaning> into) {
        for (Object referent : Json.list(root, "response", "referents")) {
            if (Boolean.TRUE.equals(Json.at(referent, "is_description"))) continue;
            String fragment = Json.str(referent, "fragment");
            if (fragment == null || fragment.isEmpty()) continue;
            for (Object annotation : Json.list(referent, "annotations")) {
                if (Boolean.TRUE.equals(Json.at(annotation, "deleted"))) continue;
                String state = Json.str(annotation, "state");
                if ("rejected".equals(state)) continue;
                String body = Json.str(annotation, "body", "plain");
                if (body == null || body.trim().isEmpty()) continue;
                Meaning m = new Meaning();
                m.fragment = fragment;
                m.body = body.trim();
                m.author = Boolean.TRUE.equals(Json.at(annotation, "verified")) || "verified".equals(state) ? BY_ARTIST
                        : "accepted".equals(state) ? BY_EDITORS : BY_COMMUNITY;
                String share = Json.str(annotation, "share_url");
                m.url = share != null ? share : Json.str(referent, "url");
                into.add(m);
            }
        }
    }
}
