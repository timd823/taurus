package com.taurus.mod.lyrics;

import com.taurus.mod.player.Track;
import io.reactivex.rxjava3.core.Single;
import io.reactivex.rxjava3.functions.Function;
import java.lang.reflect.Field;
import java.lang.reflect.Method;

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
    private static final long WAIT_UPGRADE_MS = 2500;
    private static volatile Track lastTrack;

    private LyricsHook() {}

    // Called with a com.spotify.player.model.ContextTrack every time Spotify asks whether a track has lyrics.
    public static void noteTrack(Object contextTrack) {
        try {
            Track t = Track.fromContextTrack(contextTrack);
            if (t == null) return;
            lastTrack = t;
            if (enabled) LyricsSources.prefetch(t);
        } catch (Throwable ignored) {
            // the request still goes out; the walk starts there instead
        }
    }

    // Wraps the Single<LyricsWrapperResponse> of Spotify's lyrics request.
    public static Object wrap(Object single, String trackId) {
        if (!enabled || !(single instanceof Single)) return single;
        Single s = (Single) single;
        if (wordByWord) s = s.map(new Upgrade(trackId));
        return s.onErrorResumeNext(new Fallback(trackId));
    }

    private static final class Fallback implements Function {
        private final String trackId;

        Fallback(String trackId) {
            this.trackId = trackId;
        }

        @Override
        public Object apply(Object error) throws Throwable {
            Throwable original = error instanceof Throwable ? (Throwable) error : new RuntimeException("lyrics failed");
            Lyrics l = LyricsSources.get(trackId, lastTrack, WAIT_NONE_MS);
            if (l == null) return Single.error(original);
            Object parsed = parseWrapper(SpotifyLyricsEncoder.encode(l, null, null));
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
                if (syncType(response) == 2) return response;   // Spotify's own is word timed already
                Lyrics l = LyricsSources.get(trackId, lastTrack, WAIT_UPGRADE_MS);
                if (l == null || !l.wordTimed) return response;
                Object parsed = parseWrapper(SpotifyLyricsEncoder.encode(l, null, null));
                return parsed != null ? parsed : response;
            } catch (Throwable t) {
                return response;
            }
        }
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
