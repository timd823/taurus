package com.taurus.mod.lyrics;

import io.reactivex.rxjava3.core.Single;
import io.reactivex.rxjava3.functions.Function;
import java.lang.reflect.Method;
import java.util.List;
import java.util.Map;

// Entry points called from smali patches (see scripts/patch_lyrics.py). Both take Object so the
// patched call sites need no knowledge of Spotify's obfuscated types.
public final class LyricsHook {
    public static volatile boolean enabled = true;

    private static volatile String lastUri;
    private static volatile String lastTitle;
    private static volatile String lastArtist;
    private static volatile String lastAlbum;
    private static volatile long lastDurationMs;

    private LyricsHook() {}

    // Called with a com.spotify.player.model.ContextTrack every time Spotify asks whether a track has lyrics.
    public static void noteTrack(Object contextTrack) {
        try {
            Class<?> c = contextTrack.getClass();
            Object uri = c.getMethod("uri").invoke(contextTrack);
            Object meta = c.getMethod("metadata").invoke(contextTrack);
            if (!(meta instanceof Map)) return;
            Map<?, ?> m = (Map<?, ?>) meta;
            lastTitle = str(m.get("title"));
            lastArtist = str(m.get("artist_name"));
            lastAlbum = str(m.get("album_title"));
            lastDurationMs = parseLong(str(m.get("duration")));
            lastUri = uri == null ? null : uri.toString();
        } catch (Throwable ignored) {
            lastUri = null;
        }
    }

    // Wraps the Single<LyricsWrapperResponse> of Spotify's lyrics request: if it fails (no lyrics
    // for this track), look the track up on LRCLIB and answer with a synthesized response instead.
    public static Object wrap(Object single, String trackId) {
        if (!enabled || !(single instanceof Single)) return single;
        return ((Single) single).onErrorResumeNext(new Fallback(trackId));
    }

    private static final class Fallback implements Function {
        private final String trackId;

        Fallback(String trackId) {
            this.trackId = trackId;
        }

        @Override
        public Object apply(Object error) throws Throwable {
            Throwable original = error instanceof Throwable ? (Throwable) error : new RuntimeException("lyrics failed");
            String uri = lastUri;
            if (uri == null || trackId == null || !uri.endsWith(trackId)) return Single.error(original);
            String artist = lastArtist;
            String title = lastTitle;
            if (artist == null || title == null) return Single.error(original);
            List<LyricLine> lines = LrcLibClient.fetchSynced(artist, title, lastAlbum, lastDurationMs / 1000);
            if (lines.isEmpty()) return Single.error(original);
            Object parsed = parseWrapper(SpotifyLyricsEncoder.encode(lines, lastDurationMs));
            return parsed == null ? Single.error(original) : Single.just(parsed);
        }
    }

    private static Object parseWrapper(byte[] bytes) {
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
        }
        return null;
    }

    private static String str(Object o) {
        return o == null ? null : o.toString();
    }

    private static long parseLong(String s) {
        try {
            return s == null ? 0 : Long.parseLong(s);
        } catch (NumberFormatException e) {
            return 0;
        }
    }
}
