package com.taurus.mod.lyrics;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * TTML, the shape Apple Music writes its lyrics in and the one BiniLyrics, Unison and Spicy Lyrics'
 * Apple Music copies serve, read as iOS reads it (SGTTML.m):
 *
 * <pre>
 * &lt;p begin="0:13.148" end="0:15.705"&gt;&lt;span begin="0:13.148" end="0:13.385"&gt;You&lt;/span&gt; &lt;span …&gt;called&lt;/span&gt;&lt;/p&gt;
 * </pre>
 *
 * Spans that sit flush against each other are one word in syllables (the only record of it), spans
 * with whitespace between are words. A &lt;p&gt; with no timed spans is a line timed by the line. Backing
 * vocals (a span with the x-bg role) are left out: Spotify's lyrics view has no place for them. Read
 * with a small scanner rather than an XML parser, so it runs the same on the JVM in tests.
 */
public final class Ttml {
    private static final Pattern TAG = Pattern.compile("<(/?)([A-Za-z_:][-A-Za-z0-9_:.]*)([^>]*?)(/?)>", Pattern.DOTALL);
    private static final Pattern ATTR = Pattern.compile("([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')");

    private Ttml() {}

    /** The lines, or null when the document has none. */
    public static List<Lyrics.Line> lines(String xml) {
        if (xml == null || xml.isEmpty()) return null;
        // The head's translations and pronunciations repeat the lines; only the body is read.
        int body = xml.indexOf("<body");
        String text = body >= 0 ? xml.substring(body) : xml;
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        Matcher m = TAG.matcher(text);
        int at = 0;
        boolean inLine = false;
        long lineStart = -1;
        long lineEnd = -1;
        StringBuilder plain = null;
        List<Lyrics.Word> words = null;
        boolean spaced = true;
        int depth = 0;           // spans open inside the line
        int backingDepth = 0;    // the depth of an open x-bg span, 0 when none
        int wordDepth = 0;       // the depth of the span being read as a word, 0 when none
        StringBuilder word = null;
        long wordStart = 0;
        long wordEnd = 0;
        while (m.find()) {
            String between = decode(text.substring(at, m.start()));
            at = m.end();
            if (inLine && backingDepth == 0) {
                plain.append(between);
                if (word != null) {
                    word.append(between);
                } else if (!between.isEmpty() && between.trim().isEmpty()) {
                    spaced = true;
                }
            }
            boolean closing = !m.group(1).isEmpty();
            boolean empty = !m.group(4).isEmpty();
            String name = local(m.group(2));
            String attrs = m.group(3);
            if ("p".equals(name) && !closing) {
                inLine = true;
                lineStart = clock(attr(attrs, "begin"));
                lineEnd = clock(attr(attrs, "end"));
                plain = new StringBuilder();
                words = new ArrayList<Lyrics.Word>();
                spaced = true;
                depth = backingDepth = wordDepth = 0;
                word = null;
                continue;
            }
            if ("p".equals(name) && closing) {
                if (inLine) addLine(lines, words, plain.toString(), lineStart, lineEnd);
                inLine = false;
                continue;
            }
            if (!inLine || !"span".equals(name) || empty) continue;
            if (!closing) {
                depth++;
                String role = attr(attrs, "role");
                if (backingDepth == 0 && "x-bg".equals(role)) {
                    backingDepth = depth;
                    continue;
                }
                if (backingDepth != 0 || word != null) continue;
                long start = clock(attr(attrs, "begin"));
                if (start < 0) continue;
                word = new StringBuilder();
                wordStart = start;
                wordEnd = Math.max(clock(attr(attrs, "end")), start);
                wordDepth = depth;
                continue;
            }
            if (word != null && depth == wordDepth) {
                String w = word.toString().trim();
                if (!w.isEmpty()) {
                    words.add(new Lyrics.Word(wordStart, wordEnd, w, !words.isEmpty() && !spaced));
                    spaced = false;
                }
                word = null;
                wordDepth = 0;
            }
            if (backingDepth != 0 && depth == backingDepth) backingDepth = 0;
            if (depth > 0) depth--;
        }
        return lines.isEmpty() ? null : lines;
    }

    /** Whether the document times each word (Apple's timing="Word"), else by the line. */
    public static boolean wordTimed(String xml, List<Lyrics.Line> lines) {
        if (xml != null && xml.contains("timing=\"Line\"")) return false;
        if (lines == null) return false;
        for (Lyrics.Line l : lines) if (l.words.size() > 1) return true;
        return false;
    }

    private static void addLine(List<Lyrics.Line> lines, List<Lyrics.Word> words, String plain, long start, long end) {
        if (!words.isEmpty()) {
            long s = start >= 0 ? start : words.get(0).start;
            long e = Math.max(end > s ? end : words.get(words.size() - 1).end, s);
            lines.add(new Lyrics.Line(s, e, null, words));
            return;
        }
        String text = plain.replaceAll("\\s+", " ").trim();
        if (text.isEmpty() || start < 0) return;
        lines.add(new Lyrics.Line(start, Math.max(end, start + 1), text, null));
    }

    /** The local name of a tag or attribute: "ttm:agent" is "agent". */
    private static String local(String name) {
        int colon = name.indexOf(':');
        return colon < 0 ? name : name.substring(colon + 1);
    }

    private static String attr(String attrs, String wanted) {
        Matcher a = ATTR.matcher(attrs);
        while (a.find()) {
            if (local(a.group(1)).equals(wanted)) return a.group(3) != null ? a.group(3) : a.group(4);
        }
        return null;
    }

    /** A begin or end in ms: "1.241", "0:01.241", "1:02:03.456", "1.5s", "500ms"; -1 when none of these. */
    static long clock(String value) {
        if (value == null) return -1;
        String t = value.trim();
        if (t.isEmpty()) return -1;
        double scale = 1000;
        if (t.endsWith("ms")) {
            scale = 1;
            t = t.substring(0, t.length() - 2);
        } else if (t.endsWith("s")) {
            t = t.substring(0, t.length() - 1);
        }
        String[] parts = t.split(":", -1);
        if (parts.length > 3) return -1;
        double total = 0;
        for (String part : parts) {
            if (part.isEmpty() || !part.matches("[0-9.]+")) return -1;
            try {
                total = total * 60 + Double.parseDouble(part);
            } catch (NumberFormatException e) {
                return -1;
            }
        }
        return Math.round(total * (parts.length > 1 ? 1000 : scale));
    }

    static String decode(String s) {
        if (s.indexOf('&') < 0) return s;
        return s.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'")
                .replace("&#39;", "'").replace("&amp;", "&");
    }

    static String lower(String s) {
        return s == null ? "" : s.toLowerCase(Locale.ROOT);
    }
}
