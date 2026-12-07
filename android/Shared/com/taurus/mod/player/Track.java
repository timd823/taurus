package com.taurus.mod.player;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

/** One track as Spotify's ContextTrack describes it, read by reflection (the model is unobfuscated). */
public final class Track {
    public final String uri;
    public final String title;
    public final String album;
    public final String albumUri;
    public final long durationMs;
    /** The cover ("spotify:image:…" or a URL) from the metadata, largest first; null when it has none. */
    public String image;
    public final boolean advertisement;
    /** The track's artists, the main one first. */
    public final List<String> artistUris;
    public final List<String> artistNames;

    public Track(String uri, String title, String album, String albumUri, long durationMs, boolean advertisement,
                 List<String> artistUris, List<String> artistNames) {
        this.uri = uri;
        this.title = title == null ? "" : title;
        this.album = album == null ? "" : album;
        this.albumUri = albumUri == null ? "" : albumUri;
        this.durationMs = durationMs;
        this.advertisement = advertisement;
        this.artistUris = Collections.unmodifiableList(artistUris);
        this.artistNames = Collections.unmodifiableList(artistNames);
    }

    public String artist() {
        return artistNames.isEmpty() ? "" : artistNames.get(0);
    }

    /** A song (spotify:track or a local file), not an episode, an ad or an empty slot. */
    public boolean isMusic() {
        return !advertisement && uri != null && (uri.startsWith("spotify:track:") || uri.startsWith("spotify:local:"));
    }

    /** The ContextTrack's uri() and metadata() map; null when it is not one. */
    public static Track fromContextTrack(Object contextTrack) {
        if (contextTrack == null) return null;
        Object uriObj = call(contextTrack, "uri");
        if (!(uriObj instanceof String) || ((String) uriObj).isEmpty()) return null;
        Object metaObj = call(contextTrack, "metadata");
        Map<?, ?> meta = metaObj instanceof Map ? (Map<?, ?>) metaObj : Collections.emptyMap();
        return fromMetadata((String) uriObj, meta);
    }

    public static Track fromMetadata(String uri, Map<?, ?> meta) {
        List<String> uris = new ArrayList<String>();
        List<String> names = new ArrayList<String>();
        String firstUri = str(meta, "artist_uri");
        String firstName = str(meta, "artist_name");
        if (firstUri != null || firstName != null) {
            uris.add(firstUri == null ? "" : firstUri);
            names.add(firstName == null ? "" : firstName);
        }
        for (int i = 1; i < 30; i++) {
            String u = str(meta, "artist_uri:" + i);
            String n = str(meta, "artist_name:" + i);
            if (u == null && n == null) break;
            uris.add(u == null ? "" : u);
            names.add(n == null ? "" : n);
        }
        long duration = 0;
        String d = str(meta, "duration");
        if (d != null) {
            try {
                duration = Long.parseLong(d.trim());
            } catch (NumberFormatException ignored) {
                // left at 0: unknown
            }
        }
        Track t = new Track(uri, str(meta, "title"), str(meta, "album_title"), str(meta, "album_uri"), duration,
                "true".equals(str(meta, "is_advertisement")), uris, names);
        for (String key : new String[] {"image_xlarge_url", "image_large_url", "image_url", "image_small_url"}) {
            String v = str(meta, key);
            if (v != null && !v.isEmpty()) {
                t.image = v;
                break;
            }
        }
        return t;
    }

    private static String str(Map<?, ?> meta, String key) {
        Object v = meta.get(key);
        return v == null ? null : String.valueOf(v);
    }

    // --- reflection helpers shared with PlayerWatch -------------------------------------------

    static Object call(Object target, String name) {
        try {
            Method m = target.getClass().getMethod(name);
            m.setAccessible(true);
            return m.invoke(target);
        } catch (Throwable t) {
            return null;
        }
    }

    /**
     * Spotify's Optional (Guava's, renamed by R8): the present one holds its value in its only instance
     * field, the absent one has none.
     */
    static Object unwrap(Object optional) {
        if (optional == null) return null;
        Field only = null;
        for (Field f : optional.getClass().getDeclaredFields()) {
            if (Modifier.isStatic(f.getModifiers())) continue;
            if (only != null) return optional;   // not an Optional: hand it back as it is
            only = f;
        }
        if (only == null) return null;
        try {
            only.setAccessible(true);
            return only.get(optional);
        } catch (Throwable t) {
            return null;
        }
    }
}
