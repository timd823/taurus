package com.taurus.mod.lyrics;

import java.util.ArrayList;
import java.util.List;

/**
 * Builds the bytes of Spotify's color-lyrics v3 LyricsWrapperResponse. Field numbers and types are read
 * from the decompiled proto classes (their message-info strings):
 *   wrapper{1:lyrics}
 *   lyrics{1:syncType, 2:lines (repeated), 4:provider, 5:translation, 6:language}
 *   line{1:startTimeMs, 2:endTimeMs, 3:words (the line's text), 4:syncData (repeated)}
 *   syncData{1:startTimeMs, 2:endTimeMs, 3:numChars}
 *   provider{1:name, 2:lyricsId, 3:displayName}
 *   translation{1:language{1:code}, 2:lines (repeated string)}
 * syncType: UNSYNCED 0, LINE_SYNCED 1, SYLLABLE_SYNCED 2. A line's syllables tile its text in order:
 * Spotify adds their numChars up to find where each ends (p/wgh in 9.2.2), so every character of the
 * text, spaces included, belongs to one of them.
 *
 * Spotify 9.2.8's lyrics screen asks color-lyrics v2 instead, whose ColorLyricsResponse has its own
 * layout (encodeV2), mapped by Spotify into the same lyrics model as v3 (p/fei and p/saj0 both build
 * p/ksi0 lines of p/msi0 syllables), so a syllable means the same in both:
 *   color{1:lyrics, 2:colors, 3:hasVocalRemoval}
 *   lyrics{1:syncType, 2:lines (repeated), 3:provider, 5:providerDisplayName, 9:alternatives (repeated),
 *          10:language}
 *   line{1:startTimeMs, 2:words, 3:syllables (repeated)}   (no end time: a line lasts to the next)
 *   syllable{1:startTimeMs, 2:numChars, 3:endTimeMs}
 *   colors{1:background, 2:text, 3:highlightText} (ARGB ints)
 *   alternative{1:language, 2:lines (repeated string), 3:isRtlLanguage}   (a translation)
 */
public final class SpotifyLyricsEncoder {
    public static final String KEY_DELAY = "lyrics_delay_ms";
    public static final String KEY_SIMULATE = "lyrics_simulate_words";
    /** iOS's "General delay": positive shows every line later, in ms. */
    public static volatile long delayMs;
    /** iOS's "Simulate word timing": line-timed lyrics swept word by word, each word timed by its length. */
    public static volatile boolean simulateWords;

    private SpotifyLyricsEncoder() {}

    /** The lyrics as they are sent: the delay added, and words spread over lines timed by the line alone. */
    static Lyrics prepare(Lyrics l, long delay, boolean simulate) {
        if (l == null || !l.synced) return l;
        boolean spread = simulate && !l.wordTimed;
        if (delay == 0 && !spread) return l;
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (Lyrics.Line line : l.lines) {
            long start = Math.max(0, line.start + delay);
            long end = Math.max(start, line.end + delay);
            List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
            if (l.wordTimed) {
                for (Lyrics.Word w : line.words) {
                    long ws = Math.max(0, w.start + delay);
                    words.add(new Lyrics.Word(ws, Math.max(ws, w.end + delay), w.text, w.joined));
                }
            } else if (spread) {
                words = spreadWords(line.text, start, end);
            }
            lines.add(words.isEmpty() ? new Lyrics.Line(start, end, line.text, null) : new Lyrics.Line(start, end, null, words));
        }
        return new Lyrics(lines, true, l.wordTimed || spread, l.source, l.sourceName);
    }

    /** A line's words, each given a share of the line's time by its length, as iOS simulates them. */
    static List<Lyrics.Word> spreadWords(String text, long start, long end) {
        List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
        if (text == null) return words;
        String[] parts = text.trim().split("\\s+");
        int letters = 0;
        for (String p : parts) letters += p.length();
        if (letters == 0) return words;
        // The last words of a line are often held: leave the line's final tenth to the last word.
        long span = Math.max(1, end - start);
        long sweep = parts.length > 1 ? span * 9 / 10 : span;
        long at = start;
        int seen = 0;
        for (int i = 0; i < parts.length; i++) {
            seen += parts[i].length();
            long wordEnd = i == parts.length - 1 ? end : start + sweep * seen / letters;
            words.add(new Lyrics.Word(at, Math.max(at, wordEnd), parts[i], false));
            at = wordEnd;
        }
        return words;
    }

    /** The old LRC-only entry point. */
    public static byte[] encode(List<LyricLine> lines, long durationMs) {
        return encode(Lyrics.fromLrc(lines, durationMs, "lrclib", "LRCLIB"), null, null);
    }

    /**
     * @param translation one line of translation per lyrics line, or null
     * @param translationLanguage its language code ("de"), with translation
     */
    public static byte[] encode(Lyrics original, List<String> translation, String translationLanguage) {
        Lyrics l = prepare(original, delayMs, simulateWords);
        ProtoWriter lyrics = new ProtoWriter();
        lyrics.varint(1, l.wordTimed ? 2 : l.synced ? 1 : 0);
        for (Lyrics.Line line : l.lines) {
            ProtoWriter w = new ProtoWriter();
            w.varint(1, l.synced ? line.start : 0);
            w.varint(2, l.synced ? Math.max(line.end, line.start) : 0);
            if (l.wordTimed && !line.words.isEmpty()) {
                StringBuilder text = new StringBuilder();
                for (int i = 0; i < line.words.size(); i++) {
                    Lyrics.Word word = line.words.get(i);
                    boolean spaceAfter = i + 1 < line.words.size() && !line.words.get(i + 1).joined;
                    String chunk = word.text + (spaceAfter ? " " : "");
                    text.append(chunk);
                    ProtoWriter s = new ProtoWriter();
                    s.varint(1, word.start);
                    s.varint(2, Math.max(word.end, word.start));
                    s.varint(3, chunk.length());
                    w.message(4, s);
                }
                w.string(3, text.toString());
            } else {
                w.string(3, line.text);
            }
            lyrics.message(2, w);
        }
        ProtoWriter provider = new ProtoWriter();
        provider.string(1, l.source);
        provider.string(3, l.sourceName);
        lyrics.message(4, provider);
        if (translation != null && translation.size() == l.lines.size() && translationLanguage != null) {
            lyrics.message(5, translation(translation, translationLanguage));
        }
        return new ProtoWriter().message(1, lyrics).toByteArray();
    }

    /** Spotify's colours for lyrics it has none of: grey card, dark lines, white for the sung one. */
    static final int[] DEFAULT_COLORS = {0xFF4E4E4E, 0xFF000000, 0xFFFFFFFF};

    /**
     * The same lyrics as a color-lyrics v2 ColorLyricsResponse.
     * @param colors background, text, highlightText (ARGB), or null for DEFAULT_COLORS
     */
    public static byte[] encodeV2(Lyrics original, List<String> translation, String translationLanguage, int[] colors) {
        Lyrics l = prepare(original, delayMs, simulateWords);
        ProtoWriter lyrics = new ProtoWriter();
        lyrics.varint(1, l.wordTimed ? 2 : l.synced ? 1 : 0);
        for (Lyrics.Line line : l.lines) {
            ProtoWriter w = new ProtoWriter();
            w.varint(1, l.synced ? line.start : 0);
            if (l.wordTimed && !line.words.isEmpty()) {
                StringBuilder text = new StringBuilder();
                List<ProtoWriter> syllables = new ArrayList<ProtoWriter>();
                for (int i = 0; i < line.words.size(); i++) {
                    Lyrics.Word word = line.words.get(i);
                    boolean spaceAfter = i + 1 < line.words.size() && !line.words.get(i + 1).joined;
                    String chunk = word.text + (spaceAfter ? " " : "");
                    text.append(chunk);
                    ProtoWriter s = new ProtoWriter();
                    s.varint(1, word.start);
                    s.varint(2, chunk.length());
                    s.varint(3, Math.max(word.end, word.start));
                    syllables.add(s);
                }
                w.string(2, text.toString());
                for (ProtoWriter s : syllables) w.message(3, s);
            } else {
                w.string(2, line.text);
            }
            lyrics.message(2, w);
        }
        lyrics.string(3, l.source);
        lyrics.string(5, l.sourceName);
        if (translation != null && translation.size() == l.lines.size() && translationLanguage != null) {
            lyrics.message(9, alternative(translation, translationLanguage));
        }
        int[] c = colors != null && colors.length == 3 ? colors : DEFAULT_COLORS;
        ProtoWriter colorData = new ProtoWriter();
        colorData.varint(1, c[0]);
        colorData.varint(2, c[1]);
        colorData.varint(3, c[2]);
        return new ProtoWriter().message(1, lyrics).message(2, colorData).toByteArray();
    }

    /** A v2 response whose lyrics hold only a translation (an alternative), for LyricsHook to take out. */
    public static byte[] translationOnlyV2(List<String> translation, String language) {
        ProtoWriter lyrics = new ProtoWriter();
        lyrics.message(9, alternative(translation, language));
        return new ProtoWriter().message(1, lyrics).toByteArray();
    }

    private static ProtoWriter alternative(List<String> lines, String language) {
        ProtoWriter a = new ProtoWriter();
        a.string(1, language);
        for (String s : lines) a.string(2, s == null ? "" : s);
        return a;
    }

    /** A response whose lyrics hold only a translation: the carrier LyricsHook takes the message out of. */
    public static byte[] translationOnly(List<String> translation, String language) {
        ProtoWriter lyrics = new ProtoWriter();
        lyrics.message(5, translation(translation, language));
        return new ProtoWriter().message(1, lyrics).toByteArray();
    }

    private static ProtoWriter translation(List<String> lines, String language) {
        ProtoWriter t = new ProtoWriter();
        ProtoWriter lang = new ProtoWriter();
        lang.string(1, language);
        t.message(1, lang);
        for (String s : lines) t.string(2, s == null ? "" : s);
        return t;
    }
}
