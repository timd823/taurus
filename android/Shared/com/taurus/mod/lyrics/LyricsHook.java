package com.taurus.mod.lyrics;

import com.taurus.mod.player.Track;
import io.reactivex.rxjava3.core.Single;
import io.reactivex.rxjava3.functions.Function;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Entry points called from smali patches (scripts/patch_lyrics.py). Both take Object so the patched
 * call sites need no knowledge of Spotify's obfuscated types.
 *
 * - noteTrack: Spotify asks whether a track has lyrics (forced to yes); the walk through the sources
 *   starts there, ahead of the request.
 * - wrap / wrapV2: Spotify's color-lyrics request (v3, or v2, which 9.2.8's lyrics screen asks). When it fails (Spotify has none), the sources answer instead.
 *   When it succeeds with line-timed lyrics and "word by word" is on, a source's word-timed lyrics take
 *   their place, as Taurus iOS swaps them into Spotify's own 200.
 */
public final class LyricsHook {
    public static volatile boolean enabled = true;
    /** Word-timed lyrics from a source over Spotify's own line-timed ones. */
    public static volatile boolean wordByWord = true;

    private static final long WAIT_NONE_MS = 8000;
    private static final long WAIT_UPGRADE_MS = 4000;
    private static final long WAIT_TRANSLATION_MS = 10000;
    private static volatile Track lastTrack;
    /** What each track's lyrics screen shows, as sent (delay and simulated words in): KaraokePage draws it. */
    private static final Map<String, Shown> shown = new LinkedHashMap<String, Shown>();

    /** The lyrics of one track as Spotify's lyrics screen has them, and that screen's background. */
    public static final class Shown {
        public final Lyrics lyrics;
        /** ARGB, or 0 when not known. */
        public final int background;

        Shown(Lyrics lyrics, int background) {
            this.lyrics = lyrics;
            this.background = background;
        }
    }

    /** The lyrics sent to Spotify for this track (its bare id), or null when none passed through here. */
    public static Shown shown(String trackId) {
        synchronized (shown) {
            return trackId == null ? null : shown.get(trackId);
        }
    }

    static void remember(String trackId, Lyrics prepared, int background) {
        if (trackId == null || prepared == null) return;
        synchronized (shown) {
            shown.remove(trackId);
            shown.put(trackId, new Shown(prepared, background));
            while (shown.size() > 24) shown.remove(shown.keySet().iterator().next());
        }
    }

    /** The lyrics as encode() sends them, for a page that draws them itself. */
    public static Lyrics prepared(Lyrics l) {
        return SpotifyLyricsEncoder.prepare(l, SpotifyLyricsEncoder.delayMs, SpotifyLyricsEncoder.simulateWords);
    }

    private LyricsHook() {}

    // Called with a com.spotify.player.model.ContextTrack every time Spotify asks whether a track has lyrics.
    public static void noteTrack(Object contextTrack) {
        try {
            Track t = Track.fromContextTrack(contextTrack);
            if (t == null) return;
            lastTrack = t;
            LyricsLog.add("track " + t.uri + " \"" + t.title + "\" by " + t.artist());
            if (enabled) LyricsSources.prefetch(t);
        } catch (Throwable ignored) {
            // the request still goes out; the walk starts there instead
        }
    }

    // Wraps the Single<LyricsWrapperResponse> of Spotify's color-lyrics v3 request.
    public static Object wrap(Object single, String trackId) {
        return wrap(single, trackId, false);
    }

    // Wraps the Single<ColorLyricsResponse> of Spotify's color-lyrics v2 request, the one 9.2.8's lyrics ask.
    public static Object wrapV2(Object single, String trackId) {
        return wrap(single, trackId, true);
    }

    private static Object wrap(Object single, String trackId, boolean v2) {
        LyricsLog.add("request " + trackId + (v2 ? " (v2)" : " (v3)") + (enabled ? "" : " (lyrics off)")
                + " word by word " + (wordByWord ? "on" : "off") + ", simulate " + (SpotifyLyricsEncoder.simulateWords ? "on" : "off"));
        if (!enabled || !(single instanceof Single)) return single;
        try {
            Single s = (Single) single;
            if (wordByWord || Translator.active()) s = s.map(new Upgrade(trackId, v2));
            return s.onErrorResumeNext(new Fallback(trackId, v2));
        } catch (Throwable t) {
            // Spotify's own request, untouched
            return single;
        }
    }

    private static final class Fallback implements Function {
        private final String trackId;
        private final boolean v2;

        Fallback(String trackId, boolean v2) {
            this.trackId = trackId;
            this.v2 = v2;
        }

        @Override
        public Object apply(Object error) throws Throwable {
            Throwable original = error instanceof Throwable ? (Throwable) error : new RuntimeException("lyrics failed");
            LyricsLog.add("spotify has none for " + trackId + ": " + original.getClass().getSimpleName());
            Lyrics l = LyricsSources.get(trackId, lastTrack, WAIT_NONE_MS);
            LyricsLog.add(l == null ? "  no source answered in time" : "  sent " + describe(l));
            if (l == null) return Single.error(original);
            Object parsed = encodeWithTranslation(trackId, l, v2, null);
            return parsed == null ? Single.error(original) : Single.just(parsed);
        }
    }

    private static final class Upgrade implements Function {
        private final String trackId;
        private final boolean v2;

        Upgrade(String trackId, boolean v2) {
            this.trackId = trackId;
            this.v2 = v2;
        }

        @Override
        public Object apply(Object response) {
            try {
                int type = syncType(response);
                LyricsLog.add("spotify answered " + trackId + ": " + (type == 2 ? "word timed" : type == 1 ? "line timed" : type == 0 ? "untimed" : "type " + type));
                if (wordByWord && type != 2) {   // 2: Spotify's own is word timed already
                    Lyrics l = LyricsSources.get(trackId, lastTrack, WAIT_UPGRADE_MS);
                    boolean picked = l != null && l.source != null && l.source.equals(LyricsSources.chosen(trackId));
                    LyricsLog.add("  sources so far: " + (l == null ? "none" : describe(l)) + (picked ? " (picked)" : ""));
                    if (l != null && (l.wordTimed || picked)) {
                        Object parsed = encodeWithTranslation(trackId, l, v2, response);
                        LyricsLog.add(parsed != null ? "  sent " + describe(l) : "  could not encode " + describe(l));
                        if (parsed != null) {
                            if (v2) keepSpotifysExtrasV2(response, parsed, false);
                            return parsed;
                        }
                    }
                }
                // No source has the words' times: Spotify's own lines, swept word by word, as iOS simulates.
                if (wordByWord && type == 1 && SpotifyLyricsEncoder.simulateWords) {
                    Lyrics own = fromSpotify(response);
                    if (own != null) {
                        Object parsed = encodeWithTranslation(trackId, own, v2, response);
                        LyricsLog.add(parsed != null ? "  sent Spotify's own with simulated words (" + own.lines.size() + " lines)"
                                : "  could not encode Spotify's own");
                        if (parsed != null) {
                            if (v2) keepSpotifysExtrasV2(response, parsed, true);
                            else keepSpotifysExtras(response, parsed);
                            return parsed;
                        }
                    }
                }
                if (Translator.active()) {
                    if (v2) addTranslationV2(trackId, response);
                    else addTranslation(trackId, response);
                }
            } catch (Throwable t) {
                LyricsLog.add("  upgrade failed: " + t);
            }
            LyricsLog.add("  kept Spotify's own");
            try {
                Lyrics own = fromSpotify(response);
                int[] c = v2 ? colors(response) : null;
                if (own != null) remember(trackId, prepared(own), c != null ? c[0] : 0);
            } catch (Throwable ignored) {
                // the page falls back to the sources
            }
            return response;
        }
    }

    /** @param spotifys Spotify's own v2 response, whose colours the lyrics keep, or null */
    private static Object encodeWithTranslation(String trackId, Lyrics l, boolean v2, Object spotifys) {
        List<String> tr = null;
        if (Translator.active()) {
            List<String> texts = new ArrayList<String>();
            for (Lyrics.Line line : l.lines) texts.add(line.text);
            tr = Translator.translate(trackId, texts, WAIT_TRANSLATION_MS);
        }
        String language = tr == null ? null : Translator.language();
        int[] c = v2 && spotifys != null ? colors(spotifys) : null;
        remember(trackId, prepared(l), v2 ? (c != null ? c[0] : SpotifyLyricsEncoder.DEFAULT_COLORS[0]) : 0);
        if (v2) return parseV2(SpotifyLyricsEncoder.encodeV2(l, tr, language, spotifys == null ? null : colors(spotifys)));
        return parseWrapper(SpotifyLyricsEncoder.encode(l, tr, language));
    }

    /** The colours of Spotify's v2 card (background, text, highlight), or null when it sent none. */
    private static int[] colors(Object response) {
        try {
            Object c = field(response, "colors_");
            if (c == null) return null;
            Object bg = field(c, "background_");
            Object text = field(c, "text_");
            Object hi = field(c, "highlightText_");
            if (!(bg instanceof Integer) || !(text instanceof Integer) || !(hi instanceof Integer)) return null;
            if ((Integer) bg == 0 && (Integer) text == 0 && (Integer) hi == 0) return null;
            return new int[] {(Integer) bg, (Integer) text, (Integer) hi};
        } catch (Throwable t) {
            return null;
        }
    }

    /**
     * v2: Spotify's vocal removal and language carried over to the lyrics put in its place, and when the
     * lines are its own (same count), its translations (alternatives) and their languages too.
     */
    private static void keepSpotifysExtrasV2(Object from, Object to, boolean sameLines) {
        try {
            set(to, "hasVocalRemoval_", field(from, "hasVocalRemoval_"));
            Object a = field(from, "lyrics_");
            Object b = field(to, "lyrics_");
            if (a == null || b == null) return;
            Object language = field(a, "language_");
            if (language != null && language.toString().length() > 0) set(b, "language_", language);
            set(b, "isRtlLanguage_", field(a, "isRtlLanguage_"));
            set(b, "capStatus_", field(a, "capStatus_"));
            Object ours = field(b, "alternatives_");
            boolean haveOurs = ours instanceof List && !((List<?>) ours).isEmpty();
            if (sameLines && !haveOurs && sameSize(field(a, "lines_"), field(b, "lines_"))) {
                set(b, "alternatives_", field(a, "alternatives_"));
                set(b, "translationLanguages_", field(a, "translationLanguages_"));
            }
        } catch (Throwable ignored) {
            // the lyrics without Spotify's extras still show
        }
    }

    private static boolean sameSize(Object x, Object y) {
        return x instanceof List && y instanceof List && ((List<?>) x).size() == ((List<?>) y).size();
    }

    /** v2: Gemini's translation as an alternative of Spotify's own lyrics, unless Spotify has one. */
    private static void addTranslationV2(String trackId, Object response) throws Exception {
        Object lyrics = field(response, "lyrics_");
        if (lyrics == null) return;
        Object have = field(lyrics, "alternatives_");
        if (have instanceof List && !((List<?>) have).isEmpty()) return;
        Object lines = field(lyrics, "lines_");
        if (!(lines instanceof List) || ((List<?>) lines).isEmpty()) return;
        List<String> texts = new ArrayList<String>();
        for (Object line : (List<?>) lines) {
            Object words = field(line, "words_");
            texts.add(words == null ? "" : words.toString());
        }
        List<String> tr = Translator.translate(trackId, texts, WAIT_TRANSLATION_MS);
        if (tr == null) return;
        Object carrier = parseV2(SpotifyLyricsEncoder.translationOnlyV2(tr, Translator.language()));
        Object carried = carrier == null ? null : field(field(carrier, "lyrics_"), "alternatives_");
        if (carried != null) set(lyrics, "alternatives_", carried);
    }

    /**
     * Spotify's own lyrics with Gemini's translation set into them: the translation is parsed from bytes of
     * our own (a response holding nothing else) and its message put into Spotify's lyrics_.translation_,
     * which is what Spotify's getter answers. Left alone when Spotify sent a translation itself.
     */
    private static void addTranslation(String trackId, Object response) throws Exception {
        Object lyrics = field(response, "lyrics_");
        if (lyrics == null || field(lyrics, "translation_") != null) return;
        Object lines = field(lyrics, "lines_");
        if (!(lines instanceof List) || ((List<?>) lines).isEmpty()) return;
        List<String> texts = new ArrayList<String>();
        for (Object line : (List<?>) lines) {
            Object words = field(line, "words_");
            texts.add(words == null ? "" : words.toString());
        }
        List<String> tr = Translator.translate(trackId, texts, WAIT_TRANSLATION_MS);
        if (tr == null) return;
        Object carrier = parseWrapper(translationOnly(tr, Translator.language()));
        Object carried = carrier == null ? null : field(field(carrier, "lyrics_"), "translation_");
        if (carried == null) return;
        Field f = lyrics.getClass().getDeclaredField("translation_");
        f.setAccessible(true);
        f.set(lyrics, carried);
        // hasTranslation(): the presence bit our parse set, carried over as it is
        Field bits = lyrics.getClass().getDeclaredField("bitField0_");
        bits.setAccessible(true);
        Object ours = field(field(carrier, "lyrics_"), "bitField0_");
        if (ours instanceof Integer) bits.setInt(lyrics, bits.getInt(lyrics) | (Integer) ours);
    }

    static byte[] translationOnly(List<String> tr, String language) {
        return SpotifyLyricsEncoder.translationOnly(tr, language);
    }

    /**
     * Spotify's own line-timed lyrics as ours, to be encoded again (with simulated word timing). v3 lines
     * have an end time and a provider message; v2 lines end where the next begins and name the provider
     * in two strings.
     */
    static Lyrics fromSpotify(Object wrapper) throws Exception {
        Object lyrics = field(wrapper, "lyrics_");
        Object lines = lyrics == null ? null : field(lyrics, "lines_");
        if (!(lines instanceof List) || ((List<?>) lines).isEmpty()) return null;
        List<Object> raw = new ArrayList<Object>((List<?>) lines);
        List<Lyrics.Line> out = new ArrayList<Lyrics.Line>();
        boolean wordTimed = false;
        for (int i = 0; i < raw.size(); i++) {
            Object line = raw.get(i);
            Object words = field(line, "words_");
            long start = asLong(field(line, "startTimeMs_"));
            long end = hasField(line, "endTimeMs_") ? asLong(field(line, "endTimeMs_")) : 0;
            if (end <= start) {
                end = i + 1 < raw.size() ? asLong(field(raw.get(i + 1), "startTimeMs_")) : start + 4000;
            }
            String text = words == null ? "" : words.toString();
            if (text.trim().isEmpty()) continue;
            List<Lyrics.Word> timed = wordsOf(line, text);
            if (!timed.isEmpty()) wordTimed = true;
            out.add(new Lyrics.Line(start, Math.max(end, start + 1), timed.isEmpty() ? text : null, timed.isEmpty() ? null : timed));
        }
        if (out.isEmpty()) return null;
        String name = null;
        String display = null;
        Object provider = field(lyrics, "provider_");
        if (provider instanceof String) {
            name = (String) provider;
            Object d = hasField(lyrics, "providerDisplayName_") ? field(lyrics, "providerDisplayName_") : null;
            display = d == null ? null : d.toString();
        } else if (provider != null) {
            Object n = field(provider, "name_");
            Object d = field(provider, "displayName_");
            name = n == null ? null : n.toString();
            display = d == null ? null : d.toString();
        }
        Object type = field(lyrics, "syncType_");
        boolean synced = !(type instanceof Integer) || (Integer) type != 0;
        return new Lyrics(out, synced, synced && wordTimed, name == null || name.isEmpty() ? "spotify" : name, display == null ? "" : display);
    }

    /**
     * A line's own word timing: v2's syllables_ or v3's syncData_, each a run of numChars characters of
     * the text (spaces included) with its start and end. Empty when Spotify timed the line alone.
     */
    private static List<Lyrics.Word> wordsOf(Object line, String text) throws Exception {
        List<Lyrics.Word> out = new ArrayList<Lyrics.Word>();
        String name = hasField(line, "syllables_") ? "syllables_" : hasField(line, "syncData_") ? "syncData_" : null;
        Object parts = name == null ? null : field(line, name);
        if (!(parts instanceof List) || ((List<?>) parts).isEmpty()) return out;
        int at = 0;
        boolean spaceBefore = true;
        for (Object part : (List<?>) parts) {
            int n = (int) asLong(field(part, "numChars_"));
            if (n <= 0 || at >= text.length()) continue;
            String chunk = text.substring(at, Math.min(text.length(), at + n));
            at += n;
            String word = chunk.trim();
            if (word.isEmpty()) {
                spaceBefore = true;
                continue;
            }
            long ws = asLong(field(part, "startTimeMs_"));
            long we = asLong(field(part, "endTimeMs_"));
            boolean joined = !spaceBefore && !Character.isWhitespace(chunk.charAt(0));
            out.add(new Lyrics.Word(ws, Math.max(we, ws), word, joined));
            spaceBefore = Character.isWhitespace(chunk.charAt(chunk.length() - 1));
        }
        return out;
    }

    /**
     * Spotify's language, translation and cap status carried over to the lyrics made again from its own,
     * so its Translate button and its own translation stay. Field by field, the presence bits with them
     * (LyricsV3Response's message info: translation is bit 1, language bit 2).
     */
    private static void keepSpotifysExtras(Object from, Object to) {
        try {
            Object a = field(from, "lyrics_");
            Object b = field(to, "lyrics_");
            if (a == null || b == null) return;
            int bits = 0;
            if (field(b, "translation_") == null && field(a, "translation_") != null) {
                set(b, "translation_", field(a, "translation_"));
                bits |= 2;
            }
            if (field(a, "language_") != null) {
                set(b, "language_", field(a, "language_"));
                bits |= 4;
            }
            set(b, "capStatus_", field(a, "capStatus_"));
            Object have = field(a, "bitField0_");
            Object mine = field(b, "bitField0_");
            if (have instanceof Integer && mine instanceof Integer) {
                set(b, "bitField0_", (Integer) mine | ((Integer) have & bits));
            }
        } catch (Throwable ignored) {
            // the lyrics without Spotify's extras still show
        }
    }

    private static void set(Object target, String name, Object value) throws Exception {
        Field f = target.getClass().getDeclaredField(name);
        f.setAccessible(true);
        f.set(target, value);
    }

    static String describe(Lyrics l) {
        return l.source + (l.wordTimed ? " word timed" : l.synced ? " line timed" : " untimed") + ", " + l.lines.size() + " lines";
    }

    private static long asLong(Object v) {
        return v instanceof Number ? ((Number) v).longValue() : 0;
    }

    /** syncType_ of the wrapper's lyrics_ (the proto's field names survive R8: protobuf-lite reads them). */
    static int syncType(Object wrapper) throws Exception {
        Object lyrics = field(wrapper, "lyrics_");
        Object type = lyrics == null ? null : field(lyrics, "syncType_");
        return type instanceof Integer ? (Integer) type : -1;
    }

    private static Object field(Object target, String name) throws Exception {
        Field f = target.getClass().getDeclaredField(name);
        f.setAccessible(true);
        return f.get(target);
    }

    private static boolean hasField(Object target, String name) {
        try {
            target.getClass().getDeclaredField(name);
            return true;
        } catch (NoSuchFieldException e) {
            return false;
        }
    }

    static Object parseWrapper(byte[] bytes) {
        return parse("com.spotify.lyrics.serviceretrofit.proto.v3.LyricsWrapperResponse", bytes);
    }

    static Object parseV2(byte[] bytes) {
        return parse("com.spotify.lyrics.serviceretrofit.proto.ColorLyricsResponse", bytes);
    }

    private static Object parse(String className, byte[] bytes) {
        try {
            Class<?> wrapper = Class.forName(className);
            Object parser = wrapper.getMethod("parser").invoke(null);
            for (Method m : parser.getClass().getMethods()) {
                Class<?>[] p = m.getParameterTypes();
                if (p.length == 1 && p[0] == byte[].class && m.getReturnType() != void.class) {
                    Object r = m.invoke(parser, (Object) bytes);
                    if (wrapper.isInstance(r)) return r;
                }
            }
        } catch (Throwable ignored) {
            // null: the caller keeps what it had
        }
        return null;
    }
}
