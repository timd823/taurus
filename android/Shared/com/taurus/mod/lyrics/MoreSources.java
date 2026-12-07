package com.taurus.mod.lyrics;

import android.util.Base64;
import com.taurus.mod.json.Json;
import com.taurus.mod.net.Http;
import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.Inflater;

/**
 * The sources iOS has beyond Musixmatch, NetEase and LRCLIB, ported from Taurus iOS
 * (Shared/LyricsSources/QQMusic.m, KuGou.m, BiniLyrics.m, Unison.m, SpicyLyrics.m). Each answers
 * Lyrics or null, blocking: LyricsSources asks them off the main thread.
 */
public final class MoreSources {
    private static final int TIMEOUT_MS = 6000;
    private static final String BROWSER = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) "
            + "Chrome/126.0 Mobile Safari/537.36";

    private MoreSources() {}

    private static Map<String, String> headers(String... pairs) {
        Map<String, String> h = new HashMap<String, String>();
        h.put("User-Agent", BROWSER);
        for (int i = 0; i + 1 < pairs.length; i += 2) h.put(pairs[i], pairs[i + 1]);
        return h;
    }

    private static Object getJson(String url, Map<String, String> headers) {
        return Json.tryParse(Http.get(url, headers, TIMEOUT_MS));
    }

    // --- QQ Music: line timing, Chinese catalog ---------------------------------------------------

    private static final String QQ_API = "https://u.y.qq.com/cgi-bin/musicu.fcg";
    private static final long QQ_LENGTH_SLACK_S = 6;

    public static Lyrics qqMusic(String title, String artist, long seconds) {
        String lead = Match.lead(artist);
        if (Match.key(title).isEmpty() || Match.key(lead).isEmpty()) return null;
        String search = "{\"comm\":{\"ct\":\"19\",\"cv\":\"1859\",\"uin\":\"0\"},\"req\":{\"module\":\"music.search.SearchCgiService\","
                + "\"method\":\"DoSearchForQQMusicDesktop\",\"param\":{\"query\":" + Json.quote(title + " " + lead)
                + ",\"search_type\":0,\"grp\":1,\"num_per_page\":8,\"page_num\":1}}}";
        Object found = qq(search);
        Object list = Json.at(found, "req", "data", "body", "song", "list");
        String wanted = Match.key(title);
        String songId = null;
        if (list instanceof List) {
            for (Object song : (List<?>) list) {
                String name = Json.str(song, "title");
                if (name == null) name = Json.str(song, "songname");
                if (!Match.key(name).equals(wanted)) continue;
                long length = Json.num(song, 0, "interval");
                if (seconds > 0 && length > 0 && Math.abs(length - seconds) > QQ_LENGTH_SLACK_S) continue;
                boolean sung = false;
                for (Object singer : Json.list(song, "singer")) sung |= Match.sameArtist(Json.str(singer, "name"), artist);
                String id = Json.str(song, "id");
                if (sung && id != null) {
                    songId = id;
                    break;
                }
            }
        }
        if (songId == null) return null;
        String ask = "{\"comm\":{\"ct\":\"19\",\"cv\":\"1859\",\"uin\":\"0\"},\"lyric\":{\"module\":\"music.musichallSong.PlayLyricInfo\","
                + "\"method\":\"GetPlayLyricInfo\",\"param\":{\"crypt\":0,\"qrc\":0,\"songID\":" + songId + "}}}";
        String encoded = Json.str(qq(ask), "lyric", "data", "lyric");
        if (encoded == null || encoded.isEmpty()) return null;
        String lrc;
        try {
            lrc = new String(Base64.decode(encoded, Base64.DEFAULT), "UTF-8");
        } catch (Throwable t) {
            return null;
        }
        List<LyricLine> lines = LrcParser.parse(lrc);
        return lines.isEmpty() ? null : Lyrics.fromLrc(lines, seconds * 1000, LyricsSources.QQMUSIC, "QQ Music");
    }

    private static Object qq(String body) {
        Object[] reply = Http.post(QQ_API, headers("Referer", "https://y.qq.com/", "Accept", "application/json",
                "Content-Type", "application/json"), body, TIMEOUT_MS);
        return reply == null || !(reply[1] instanceof String) ? null : Json.tryParse((String) reply[1]);
    }

    // --- KuGou: word timing, Chinese catalog ------------------------------------------------------

    private static final String KUGOU_SEARCH = "https://krcs.kugou.com/search";
    private static final String KUGOU_DOWNLOAD = "https://lyrics.kugou.com/download";
    private static final long KUGOU_LENGTH_SLACK_MS = 8000;
    private static final int KUGOU_TRIED = 3;
    private static final int MOST_BYTES = 1 << 20;
    private static final byte[] KRC_KEY = {64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, (byte) 206, (byte) 210, 110, 105};

    public static Lyrics kuGou(String title, String artist, long seconds) {
        String wanted = Match.key(title);
        String lead = Match.lead(artist);
        if (wanted.isEmpty() || Match.key(lead).isEmpty()) return null;
        long ms = seconds * 1000;
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("ver", "1");
        q.put("man", "yes");
        q.put("client", "mobi");
        q.put("hash", "");
        q.put("album_audio_id", "");
        q.put("keyword", lead + " - " + title);
        if (ms > 0) q.put("duration", String.valueOf(ms));
        Object root = getJson(KUGOU_SEARCH + "?" + Http.query(q), headers());
        List<Object> fitting = new ArrayList<Object>();
        for (Object c : Json.list(root, "candidates")) {
            String id = Json.str(c, "id");
            String key = Json.str(c, "accesskey");
            if (id == null || id.isEmpty() || key == null || key.isEmpty()) continue;
            if ("ugc".equals(Json.str(c, "product_from"))) continue;
            if (!Match.key(Json.str(c, "song")).equals(wanted)) continue;
            if (!Match.sameArtist(Json.str(c, "singer"), lead)) continue;
            long d = Json.num(c, 0, "duration");
            if (ms > 0 && d > 0 && Math.abs(d - ms) > KUGOU_LENGTH_SLACK_MS) continue;
            fitting.add(c);
        }
        // Closest in length first: sorted by hand (no Comparator: d8 here trips over its bridge method).
        for (int i = 1; i < fitting.size(); i++) {
            for (int j = i; j > 0 && off(fitting.get(j), ms) < off(fitting.get(j - 1), ms); j--) {
                Object t = fitting.get(j);
                fitting.set(j, fitting.get(j - 1));
                fitting.set(j - 1, t);
            }
        }
        for (int i = 0; i < fitting.size() && i < KUGOU_TRIED; i++) {
            Object c = fitting.get(i);
            Map<String, String> d = new LinkedHashMap<String, String>();
            d.put("ver", "1");
            d.put("client", "pc");
            d.put("id", Json.str(c, "id"));
            d.put("accesskey", Json.str(c, "accesskey"));
            d.put("fmt", "krc");
            d.put("charset", "utf8");
            Object got = getJson(KUGOU_DOWNLOAD + "?" + Http.query(d), headers());
            if (Json.num(got, 0, "status") != 200) continue;
            Lyrics l = fromKrc(Json.str(got, "content"));
            if (l != null) return l;
        }
        return null;
    }

    private static long off(Object candidate, long ms) {
        return Math.abs(Json.num(candidate, 0, "duration") - ms);
    }

    /** base64 of "krc1" + zlib of the text XORed with KuGou's key, then the KRC text. */
    static Lyrics fromKrc(String content) {
        if (content == null) return null;
        byte[] packed;
        try {
            packed = Base64.decode(content, Base64.DEFAULT);
        } catch (Throwable t) {
            return null;
        }
        if (packed.length <= 4 || packed.length > MOST_BYTES || packed[0] != 'k' || packed[1] != 'r' || packed[2] != 'c'
                || packed[3] != '1') {
            return null;
        }
        byte[] zipped = new byte[packed.length - 4];
        for (int i = 0; i < zipped.length; i++) zipped[i] = (byte) (packed[i + 4] ^ KRC_KEY[i % KRC_KEY.length]);
        Inflater inflater = new Inflater();
        try {
            inflater.setInput(zipped);
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            while (!inflater.finished() && out.size() < MOST_BYTES) {
                int n = inflater.inflate(buf);
                if (n == 0 && (inflater.needsInput() || inflater.needsDictionary())) break;
                out.write(buf, 0, n);
            }
            return krcText(new String(out.toByteArray(), "UTF-8"));
        } catch (Throwable t) {
            return null;
        } finally {
            inflater.end();
        }
    }

    private static final Pattern KRC_HEAD = Pattern.compile("^\\[(\\d+),(\\d+)\\]");
    private static final Pattern KRC_PIECE = Pattern.compile("<(\\d+),(\\d+),-?\\d+>");

    /** [lineStart,lineLength]<offset,length,0>piece…: pieces timed from the line's start. */
    static Lyrics krcText(String krc) {
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (String row : krc.split("\n")) {
            row = row.replace("\r", "");
            Matcher head = KRC_HEAD.matcher(row);
            if (!head.find()) continue;
            long lineStart = Long.parseLong(head.group(1));
            long lineLength = Long.parseLong(head.group(2));
            List<int[]> spans = new ArrayList<int[]>();
            List<long[]> times = new ArrayList<long[]>();
            Matcher p = KRC_PIECE.matcher(row);
            p.region(head.end(), row.length());
            while (p.find()) {
                spans.add(new int[] {p.start(), p.end()});
                times.add(new long[] {Long.parseLong(p.group(1)), Long.parseLong(p.group(2))});
            }
            List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
            boolean spaced = true;
            for (int i = 0; i < spans.size(); i++) {
                int from = spans.get(i)[1];
                int to = i + 1 < spans.size() ? spans.get(i + 1)[0] : row.length();
                String raw = row.substring(from, to);
                String text = raw.trim();
                long start = lineStart + times.get(i)[0];
                long end = start + Math.max(times.get(i)[1], 1);
                if (!text.isEmpty()) {
                    boolean leadingSpace = raw.length() > 0 && Character.isWhitespace(raw.charAt(0));
                    boolean joined = !words.isEmpty() && !spaced && !leadingSpace;
                    words.add(new Lyrics.Word(start, end, text, joined));
                }
                spaced = text.isEmpty() || (raw.length() > 0 && Character.isWhitespace(raw.charAt(raw.length() - 1)));
            }
            if (words.isEmpty()) continue;
            long end = Math.max(lineStart + lineLength, words.get(words.size() - 1).end);
            lines.add(new Lyrics.Line(lineStart, end, Lyrics.wordsText(words), words));
        }
        return lines.isEmpty() ? null : new Lyrics(lines, true, true, LyricsSources.KUGOU, "KuGou");
    }

    // --- BiniLyrics: Apple Music's word timing ----------------------------------------------------

    private static final String BINI_API = "https://lyrics-api.binimum.org/";
    private static final long BINI_LENGTH_SLACK_S = 4;

    public static Lyrics biniLyrics(String title, String artist, String album, long seconds) {
        if (title == null || title.isEmpty() || artist == null || artist.isEmpty()) return null;
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("track", title);
        q.put("artist", artist);
        if (seconds > 0) q.put("duration", String.valueOf(seconds));
        if (album != null && !album.isEmpty()) q.put("album", album);
        Object root = getJson(BINI_API + "?" + Http.query(q), headers());
        Object best = null;
        boolean bestWord = false;
        long bestOff = Long.MAX_VALUE;
        for (Object found : Json.list(root, "results")) {
            if (Json.str(found, "lyricsUrl") == null) continue;
            long length = Json.num(found, 0, "duration");
            long off = seconds > 0 && length > 0 ? Math.abs(length - seconds) : 0;
            if (off > BINI_LENGTH_SLACK_S) continue;
            boolean word = "word".equals(Json.str(found, "timing_type"));
            if (best != null && !(word && !bestWord) && (bestWord != word || off >= bestOff)) continue;
            best = found;
            bestWord = word;
            bestOff = off;
        }
        if (best == null) return null;
        String ttml = Http.get(Json.str(best, "lyricsUrl"), headers(), TIMEOUT_MS);
        List<Lyrics.Line> lines = Ttml.lines(ttml);
        if (lines == null) return null;
        return new Lyrics(lines, true, bestWord && Ttml.wordTimed(ttml, lines), LyricsSources.BINILYRICS, "BiniLyrics");
    }

    // --- Unison: hand-timed, few tracks -----------------------------------------------------------

    private static final String UNISON_API = "https://unison.boidu.dev/lyrics";

    public static Lyrics unison(String title, String artist, String album, long seconds) {
        if (title == null || title.isEmpty() || artist == null || artist.isEmpty()) return null;
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("song", title);
        q.put("artist", artist);
        if (seconds > 0) q.put("duration", String.valueOf(seconds));
        if (album != null && !album.isEmpty()) q.put("album", album);
        Object data = Json.at(getJson(UNISON_API + "?" + Http.query(q), headers()), "data");
        if (!(data instanceof Map) || !"ttml".equals(Json.str(data, "format"))) return null;
        long length = Json.num(data, 0, "duration");
        if (seconds > 0 && length > 0 && Math.abs(length - seconds) > BINI_LENGTH_SLACK_S) return null;
        String ttml = Json.str(data, "lyrics");
        List<Lyrics.Line> lines = Ttml.lines(ttml);
        if (lines == null) return null;
        boolean word = "richsync".equals(Json.str(data, "syncType"));
        return new Lyrics(lines, true, word, LyricsSources.UNISON, "Unison");
    }

    // --- Spicy Lyrics: community word syncs, the user's own key ----------------------------------

    private static final String SPICY_API = "https://api.spicylyrics.org/v1/lyrics/";
    /** The user's publishable key (sl_pk_…), set on the Sources page; without one the source passes. */
    public static volatile String spicyKey;

    public static Lyrics spicyLyrics(String trackId) {
        String key = spicyKey;
        if (key == null || key.isEmpty() || trackId == null || trackId.length() != 22) return null;
        String body = Http.get(SPICY_API + trackId, headers("Authorization", "Bearer " + key, "Accept", "application/json",
                "User-Agent", "Taurus-Android (Spotify for Android lyrics, by track id)"), TIMEOUT_MS);
        return spicyResult(Json.tryParse(body));
    }

    static Lyrics spicyResult(Object root) {
        Object b = Json.at(root, "Body");
        if (!(b instanceof Map)) return null;
        String type = Json.str(b, "Type");
        String name = spicyCredit(b);
        if ("Syllable".equals(type)) {
            List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
            for (Object item : Json.list(b, "Content")) {
                Object lead = Json.at(item, "Lead");
                List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
                boolean runsOn = false;
                for (Object s : Json.list(lead, "Syllables")) {
                    String text = Json.str(s, "Text");
                    if (text == null || text.trim().isEmpty()) continue;
                    long start = ms(Json.at(s, "StartTime"));
                    long end = Math.max(ms(Json.at(s, "EndTime")), start);
                    words.add(new Lyrics.Word(start, end, text.trim(), !words.isEmpty() && runsOn));
                    runsOn = Boolean.TRUE.equals(Json.at(s, "IsPartOfWord"));
                }
                if (words.isEmpty()) continue;
                Object ls = Json.at(lead, "StartTime");
                Object le = Json.at(lead, "EndTime");
                long start = ls != null ? ms(ls) : words.get(0).start;
                long end = Math.max(le != null ? ms(le) : words.get(words.size() - 1).end, start);
                lines.add(new Lyrics.Line(start, end, null, words));
            }
            return lines.isEmpty() ? null : new Lyrics(lines, true, true, LyricsSources.SPICY, name);
        }
        if ("Line".equals(type)) {
            List<long[]> times = new ArrayList<long[]>();
            List<String> texts = new ArrayList<String>();
            for (Object item : Json.list(b, "Content")) {
                String text = Json.str(item, "Text");
                if (text == null || text.trim().isEmpty() || "♪".equals(text.trim())) continue;
                long start = ms(Json.at(item, "StartTime"));
                times.add(new long[] {start, Math.max(ms(Json.at(item, "EndTime")), start + 1)});
                texts.add(text);
            }
            List<Lyrics.Line> lines = Match.lineTimed(times, texts);
            return lines.isEmpty() ? null : new Lyrics(lines, true, false, LyricsSources.SPICY, name);
        }
        if ("Static".equals(type)) {
            List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
            for (Object row : Json.list(b, "Lines")) {
                String text = Json.str(row, "Text");
                if (text == null || text.trim().isEmpty()) continue;
                lines.add(new Lyrics.Line(0, 0, text.trim(), null));
            }
            return lines.isEmpty() ? null : new Lyrics(lines, false, false, LyricsSources.SPICY, name);
        }
        return null;
    }

    /** The provider, named as the API's terms ask: the catalog it came from, or the people who synced it. */
    static String spicyCredit(Object body) {
        String source = Json.str(body, "source");
        if ("apple_music".equals(source)) return "Apple Music via Spicy Lyrics";
        if ("spotify".equals(source)) return "Spotify via Spicy Lyrics";
        String maker = Json.str(body, "UploadAttribution", "Maker", "username");
        String uploader = Json.str(body, "UploadAttribution", "Uploader", "username");
        if (maker != null && uploader != null && !maker.equals(uploader)) {
            return "Spicy Lyrics, synced by " + maker + ", uploaded by " + uploader;
        }
        if (maker != null || uploader != null) return "Spicy Lyrics, synced by " + (maker != null ? maker : uploader);
        return "Spicy Lyrics";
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
}
