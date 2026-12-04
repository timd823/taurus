package com.taurus.mod.lyrics;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * Lyrics as a source answers them: lines with their times, and for word-timed sources the time of
 * every word. What SpotifyLyricsEncoder turns into Spotify's own response.
 */
public final class Lyrics {
    public static final class Word {
        public final long start;
        public final long end;
        public final String text;
        /** Runs on from the word before it with no space between (a syllable, or CJK). */
        public final boolean joined;

        public Word(long start, long end, String text, boolean joined) {
            this.start = start;
            this.end = end;
            this.text = text;
            this.joined = joined;
        }
    }

    public static final class Line {
        public final long start;
        public long end;
        public final String text;
        public final List<Word> words;

        public Line(long start, long end, String text, List<Word> words) {
            this.start = start;
            this.end = end;
            this.words = words == null ? Collections.<Word>emptyList() : words;
            this.text = text != null ? text : wordsText(this.words);
        }
    }

    public final List<Line> lines;
    public final boolean synced;
    public final boolean wordTimed;
    /** The source's key ("musixmatch") and the name Spotify shows under the lyrics ("Musixmatch"). */
    public final String source;
    public final String sourceName;

    public Lyrics(List<Line> lines, boolean synced, boolean wordTimed, String source, String sourceName) {
        this.lines = lines;
        this.synced = synced;
        this.wordTimed = wordTimed && synced;
        this.source = source;
        this.sourceName = sourceName;
    }

    /** Line-timed lyrics from LRC lines, each ending where the next starts. */
    public static Lyrics fromLrc(List<LyricLine> lrc, long durationMs, String source, String sourceName) {
        List<Line> lines = new ArrayList<Line>();
        for (int i = 0; i < lrc.size(); i++) {
            LyricLine l = lrc.get(i);
            long end = i + 1 < lrc.size() ? lrc.get(i + 1).startMs : (durationMs > l.startMs ? durationMs : l.startMs + 5000);
            lines.add(new Line(l.startMs, end, l.text, null));
        }
        return new Lyrics(lines, true, false, source, sourceName);
    }

    public static String wordsText(List<Word> words) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < words.size(); i++) {
            Word w = words.get(i);
            if (i > 0 && !w.joined) sb.append(' ');
            sb.append(w.text);
        }
        return sb.toString();
    }

    /**
     * Whether a piece of text is of a script written without spaces (Chinese, Japanese kana, Thai): each
     * of its syllables stands as a word of its own, never run together with the next.
     */
    public static boolean unspaced(String text) {
        boolean cjkSeen = false;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            boolean cjk = (c >= 0x3040 && c <= 0x30FF) || (c >= 0x3400 && c <= 0x9FFF) || (c >= 0xF900 && c <= 0xFAFF)
                    || (c >= 0x0E00 && c <= 0x0E7F) || (c >= 0xFF66 && c <= 0xFF9F);
            if (cjk) {
                cjkSeen = true;
            } else if (Character.isLetterOrDigit(c)) {
                return false;   // a spaced script's letters; punctuation beside CJK changes nothing
            }
        }
        return cjkSeen;
    }
}
