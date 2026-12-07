package com.taurus.mod.lyrics;

import com.taurus.mod.player.Track;
import io.reactivex.rxjava3.core.Single;
import io.reactivex.rxjava3.functions.Function;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.List;

/**
 * Entry points called from smali patches (scripts/patch_lyrics.py). Both take Object so the patched
 * call sites need no knowledge of Spotify's obfuscated types.
 *
 * - noteTrack: Spotify asks whether a track has lyrics (forced to yes); the walk through the sources
 *   starts there, ahead of the request.
 * - wrap: Spotify's color-lyrics request. When it fails (Spotify has none), the sources answer instead.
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

    // Wraps the Single<LyricsWrapperResponse> of Spotify's lyrics request.
    public static Object wrap(Object single, String trackId) {
        LyricsLog.add("request " + trackId + (enabled ? "" : " (lyrics off)")
                + " word by word " + (wordByWord ? "on" : "off") + ", simulate " + (SpotifyLyricsEncoder.simulateWords ? "on" : "off"));
        if (!enabled || !(single instanceof Single)) return single;
        try {
            Single s = (Single) single;
            if (wordByWord || Translator.active()) s = s.map(new Upgrade(trackId));
            return s.onErrorResumeNext(new Fallback(trackId));
        } catch (Throwable t) {
            // Spotify's own request, untouched
            return single;
        }
    }

    private static final class Fallback implements Function {
        private final String trackId;

        Fallback(String trackId) {
            this.trackId = trackId;
        }

        @Override
        public Object apply(Object error) throws Throwable {
            Throwable original = error instanceof Throwable ? (Throwable) error : new RuntimeException("lyrics failed");
            LyricsLog.add("spotify has none for " + trackId + ": " + original.getClass().getSimpleName());
            Lyrics l = LyricsSources.get(trackId, lastTrack, WAIT_NONE_MS);
            LyricsLog.add(l == null ? "  no source answered in time" : "  sent " + describe(l));
            if (l == null) return Single.error(original);
            Object parsed = encodeWithTranslation(trackId, l);
            return parsed == null ? Single.error(original) : Single.just(parsed);
        }
    }

    private static final class Upgrade implements Function {
        private final String trackId;

        Upgrade(String trackId) {
            this.trackId = trackId;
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
                        Object parsed = encodeWithTranslation(trackId, l);
                        LyricsLog.add(parsed != null ? "  sent " + describe(l) : "  could not encode " + describe(l));
                        if (parsed != null) return parsed;
                    }
                }
                // No source has the words' times: Spotify's own lines, swept word by word, as iOS simulates.
                if (wordByWord && type == 1 && SpotifyLyricsEncoder.simulateWords) {
                    Lyrics own = fromSpotify(response);
                    if (own != null) {
                        Object parsed = encodeWithTranslation(trackId, own);
                        LyricsLog.add(parsed != null ? "  sent Spotify's own with simulated words (" + own.lines.size() + " lines)"
                                : "  could not encode Spotify's own");
                        if (parsed != null) {
                            keepSpotifysExtras(response, parsed);
                            return parsed;
                        }
                    }
                }
                if (Translator.active()) addTranslation(trackId, response);
            } catch (Throwable t) {
                LyricsLog.add("  upgrade failed: " + t);
            }
            LyricsLog.add("  kept Spotify's own");
            return response;
        }
    }

    private static Object encodeWithTranslation(String trackId, Lyrics l) {
        List<String> tr = null;
        if (Translator.active()) {
            List<String> texts = new ArrayList<String>();
            for (Lyrics.Line line : l.lines) texts.add(line.text);
            tr = Translator.translate(trackId, texts, WAIT_TRANSLATION_MS);
        }
        return parseWrapper(SpotifyLyricsEncoder.encode(l, tr, tr == null ? null : Translator.language()));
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

    /** Spotify's own line-timed lyrics as ours, to be encoded again (with simulated word timing). */
    static Lyrics fromSpotify(Object wrapper) throws Exception {
        Object lyrics = field(wrapper, "lyrics_");
        Object lines = lyrics == null ? null : field(lyrics, "lines_");
        if (!(lines instanceof List) || ((List<?>) lines).isEmpty()) return null;
        List<Object> raw = new ArrayList<Object>((List<?>) lines);
        List<Lyrics.Line> out = new ArrayList<Lyrics.Line>();
        for (int i = 0; i < raw.size(); i++) {
            Object line = raw.get(i);
            Object words = field(line, "words_");
            long start = asLong(field(line, "startTimeMs_"));
            long end = asLong(field(line, "endTimeMs_"));
            if (end <= start) {
                end = i + 1 < raw.size() ? asLong(field(raw.get(i + 1), "startTimeMs_")) : start + 4000;
            }
            String text = words == null ? "" : words.toString();
            if (text.trim().isEmpty()) continue;
            out.add(new Lyrics.Line(start, Math.max(end, start + 1), text, null));
        }
        if (out.isEmpty()) return null;
        String name = null;
        String display = null;
        Object provider = field(lyrics, "provider_");
        if (provider != null) {
            Object n = field(provider, "name_");
            Object d = field(provider, "displayName_");
            name = n == null ? null : n.toString();
            display = d == null ? null : d.toString();
        }
        return new Lyrics(out, true, false, name == null ? "spotify" : name, display == null ? "" : display);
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

    static Object parseWrapper(byte[] bytes) {
        try {
            Class<?> wrapper = Class.forName("com.spotify.lyrics.serviceretrofit.proto.v3.LyricsWrapperResponse");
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
