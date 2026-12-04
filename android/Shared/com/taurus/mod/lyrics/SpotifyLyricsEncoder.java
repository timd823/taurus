package com.taurus.mod.lyrics;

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
 */
public final class SpotifyLyricsEncoder {
    private SpotifyLyricsEncoder() {}

    /** The old LRC-only entry point. */
    public static byte[] encode(List<LyricLine> lines, long durationMs) {
        return encode(Lyrics.fromLrc(lines, durationMs, "lrclib", "LRCLIB"), null, null);
    }

    /**
     * @param translation one line of translation per lyrics line, or null
     * @param translationLanguage its language code ("de"), with translation
     */
    public static byte[] encode(Lyrics l, List<String> translation, String translationLanguage) {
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
