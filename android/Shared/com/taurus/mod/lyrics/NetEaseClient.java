package com.taurus.mod.lyrics;

import com.taurus.mod.json.Json;
import com.taurus.mod.net.Http;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Word-timed lyrics from NetEase Cloud Music's yrc, ported from Taurus iOS (NetEase.m): searched by
 * title and lead artist, and a recording only taken when its length is within 3 s of the track's, so
 * the words fall on the same beat as what Spotify plays.
 */
public final class NetEaseClient {
    private static final String API = "https://music.163.com/api/";
    private static final int TIMEOUT_MS = 5000;
    private static final long LENGTH_SLACK_S = 3;
    private static final int TRIED_SONGS = 3;
    private static final Pattern HEADER = Pattern.compile("^\\[(\\d+),(\\d+)\\]");
    private static final Pattern PIECE = Pattern.compile("\\((\\d+),(\\d+),-?\\d+\\)");

    private NetEaseClient() {}

    public static Lyrics fetch(String title, String artist, long durationSec) {
        if (title == null || title.isEmpty() || artist == null || artist.isEmpty() || durationSec <= 0) return null;
        String lead = artist.split(" feat")[0].toLowerCase();
        Map<String, String> q = new LinkedHashMap<String, String>();
        q.put("s", title + " " + lead);
        q.put("type", "1");
        q.put("limit", "10");
        Object root = get("search/get", q);
        List<Object> fitting = new ArrayList<Object>();
        List<Long> gaps = new ArrayList<Long>();
        for (Object song : Json.list(root, "result", "songs")) {
            long gap = Math.abs(Json.num(song, 0, "duration") / 1000 - durationSec);
            if (gap > LENGTH_SLACK_S) continue;
            boolean credited = false;
            for (Object a : Json.list(song, "artists")) {
                String name = Json.str(a, "name");
                if (name == null || name.isEmpty()) continue;
                name = name.toLowerCase();
                if (name.contains(lead) || lead.contains(name)) {
                    credited = true;
                    break;
                }
            }
            if (!credited) continue;
            // closest length first
            int at = gaps.size();
            while (at > 0 && gaps.get(at - 1) > gap) at--;
            gaps.add(at, gap);
            fitting.add(at, song);
        }
        for (int i = 0; i < fitting.size() && i < TRIED_SONGS; i++) {
            String id = Json.str(fitting.get(i), "id");
            if (id == null) continue;
            Map<String, String> lq = new LinkedHashMap<String, String>();
            lq.put("id", id);
            lq.put("lv", "1");
            lq.put("yv", "1");
            lq.put("tv", "-1");
            String yrc = Json.str(get("song/lyric/v1", lq), "yrc", "lyric");
            Lyrics l = yrc == null ? null : fromYrc(yrc);
            if (l != null) return l;
        }
        return null;
    }

    // [43060,3600](43060,120,0)To (43180,330,0)seize (43510,420,0)everything ...
    // A line's start and length in ms, then each piece's start and length before its text. A piece not
    // ending in a space runs on into the next one.
    static Lyrics fromYrc(String body) {
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (String row : body.split("\n")) {
            row = row.replace("\r", "");
            Matcher head = HEADER.matcher(row);
            if (!head.find()) continue;
            long lineStart = Long.parseLong(head.group(1));
            long lineLength = Long.parseLong(head.group(2));
            List<int[]> spans = new ArrayList<int[]>();
            List<long[]> times = new ArrayList<long[]>();
            Matcher p = PIECE.matcher(row);
            p.region(head.end(), row.length());
            while (p.find()) {
                spans.add(new int[] {p.start(), p.end()});
                times.add(new long[] {Long.parseLong(p.group(1)), Long.parseLong(p.group(2))});
            }
            List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
            boolean open = false;
            boolean spaced = true;
            for (int i = 0; i < spans.size(); i++) {
                int from = spans.get(i)[1];
                int to = i + 1 < spans.size() ? spans.get(i + 1)[0] : row.length();
                String raw = row.substring(from, to);
                String text = raw.trim();
                long start = times.get(i)[0];
                long end = start + Math.max(times.get(i)[1], 1);
                boolean unspaced = Lyrics.unspaced(text);
                int last = words.size() - 1;
                if (!text.isEmpty() && open && last >= 0 && !unspaced) {
                    Lyrics.Word w = words.get(last);
                    words.set(last, new Lyrics.Word(w.start, end, w.text + text, w.joined));
                } else if (!text.isEmpty()) {
                    words.add(new Lyrics.Word(start, end, text, !spaced));
                    open = !unspaced;
                    spaced = false;
                }
                if (raw.length() > text.length() || text.isEmpty()) {
                    open = false;
                    spaced = true;
                }
            }
            if (words.isEmpty()) continue;
            long end = Math.max(lineStart + lineLength, words.get(words.size() - 1).end);
            lines.add(new Lyrics.Line(lineStart, end, Lyrics.wordsText(words), words));
        }
        return lines.isEmpty() ? null : new Lyrics(lines, true, true, "netease", "NetEase");
    }

    private static Object get(String path, Map<String, String> query) {
        Map<String, String> headers = new HashMap<String, String>();
        headers.put("Referer", "https://music.163.com");
        return Json.tryParse(Http.get(API + path + "?" + Http.query(query), headers, TIMEOUT_MS));
    }
}
