package com.taurus.mod.edits;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.media.MediaMetadata;
import com.taurus.mod.json.Json;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.security.MessageDigest;
import java.util.AbstractMap;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;

/**
 * Edit info: a song's title, artist, album and cover as the user wants them, laid over what Spotify tells
 * Android about the song playing (the lock screen, the notification, Bluetooth and car displays). Neither the
 * song nor Spotify's own screens change. Edits are kept in the mod's preferences as "edit." + URI, a small
 * JSON object, so backup, restore and reset cover them; covers are files named after the URI.
 */
public final class TrackEdits extends AbstractMap {
    public static final String PREFIX = "edit.";
    public static final String TITLE = "title";
    public static final String ARTIST = "artist";
    public static final String ALBUM = "album";
    public static final String COVER = "cover";

    /** Read by the patched setMetadata call sites: get(metadata) answers an edited copy or null. */
    public static Map gate;

    private final SharedPreferences prefs;
    private final File covers;
    /** What Spotify handed over last, unedited, so a removed edit can be taken back at once. */
    private volatile MediaMetadata lastFromSpotify;

    TrackEdits(SharedPreferences prefs, File covers) {
        this.prefs = prefs;
        this.covers = covers;
    }

    public static void install(Context context, SharedPreferences prefs) {
        TrackEdits edits = new TrackEdits(prefs, coversDir(context));
        gate = edits;
        PlayerWatch.addListener(new Repush(edits));
    }

    /**
     * Spotify can hand over a new song's metadata a moment before the player state names the song, and the
     * edit is skipped then; once the song is seen playing, its metadata is read back from the session and
     * handed over again, edited. Also used when an edit is saved.
     */
    public static void repush() {
        if (gate instanceof TrackEdits) ((TrackEdits) gate).push();
    }

    /** After an edit is removed: hands Spotify's own metadata back to Android. */
    public static void restore() {
        if (!(gate instanceof TrackEdits)) return;
        MediaMetadata original = ((TrackEdits) gate).lastFromSpotify;
        android.media.session.MediaSession session = com.taurus.mod.player.Captured.session;
        try {
            if (original != null && session != null) session.setMetadata(original);
        } catch (Throwable ignored) {
            // The session went away.
        }
    }

    void push() {
        try {
            android.media.session.MediaSession session = com.taurus.mod.player.Captured.session;
            if (session == null) return;
            MediaMetadata now = session.getController().getMetadata();
            if (now == null) return;
            MediaMetadata edited = edited(now);
            if (edited != null) session.setMetadata(edited);
        } catch (Throwable ignored) {
            // The session went away.
        }
    }

    static final class Repush implements PlayerWatch.Listener {
        private final TrackEdits edits;

        Repush(TrackEdits edits) {
            this.edits = edits;
        }

        @Override
        public void onTrackPlaying(Track track) {
            edits.push();
        }

        @Override
        public void onTrackEnded(Track track, long listenedMs) {}
    }

    public static File coversDir(Context context) {
        return new File(context.getFilesDir(), "taurus/covers");
    }

    /** The edit for a URI (title, artist, album, cover: each present only when set), empty if none. */
    public static Map<String, String> editFor(SharedPreferences prefs, String uri) {
        Map<String, String> out = new LinkedHashMap<String, String>();
        if (uri == null) return out;
        Object root = Json.tryParse(prefs.getString(PREFIX + uri, null));
        for (String key : new String[] {TITLE, ARTIST, ALBUM, COVER}) {
            String v = Json.str(root, key);
            if (v != null && !v.trim().isEmpty()) out.put(key, v.trim());
        }
        return out;
    }

    /** Stores the edit; names equal to the song's own or empty are dropped, nothing left removes it. */
    public static void save(SharedPreferences prefs, Track original, Map<String, String> edit) {
        StringBuilder json = new StringBuilder("{");
        String[][] fields = {
            {TITLE, original.title}, {ARTIST, original.artist()}, {ALBUM, original.album}, {COVER, null},
        };
        for (String[] f : fields) {
            String v = edit.get(f[0]);
            if (v == null || v.trim().isEmpty() || v.trim().equals(f[1])) continue;
            if (json.length() > 1) json.append(',');
            json.append(Json.quote(f[0])).append(':').append(Json.quote(v.trim()));
        }
        json.append('}');
        if (json.length() == 2) prefs.edit().remove(PREFIX + original.uri).apply();
        else prefs.edit().putString(PREFIX + original.uri, json.toString()).apply();
    }

    /** Reads a picked picture, at most 1024 pixels across, into a cover file for the URI; its file name. */
    public static String storeCover(Context context, String uri, InputStream in) throws IOException {
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        byte[] bytes = readAll(in);
        bounds.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
        if (bounds.outWidth <= 0) throw new IOException("that file is not a picture");
        BitmapFactory.Options options = new BitmapFactory.Options();
        options.inSampleSize = 1;
        while (Math.max(bounds.outWidth, bounds.outHeight) / options.inSampleSize > 1024) options.inSampleSize *= 2;
        Bitmap bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.length, options);
        if (bitmap == null) throw new IOException("that picture can't be read");
        File dir = coversDir(context);
        if (!dir.isDirectory() && !dir.mkdirs()) throw new IOException("can't write " + dir);
        String name = hash(uri) + ".jpg";
        FileOutputStream out = new FileOutputStream(new File(dir, name));
        try {
            bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out);
        } finally {
            out.close();
        }
        return name;
    }

    /** Called with the metadata Spotify is about to hand Android. */
    @Override
    public Object get(Object key) {
        if (!(key instanceof MediaMetadata)) return null;
        lastFromSpotify = (MediaMetadata) key;
        try {
            return edited((MediaMetadata) key);
        } catch (Throwable t) {
            return null;
        }
    }

    private MediaMetadata edited(MediaMetadata m) {
        Track playing = PlayerWatch.current();
        if (playing == null) return null;
        Map<String, String> edit = editFor(prefs, playing.uri);
        if (edit.isEmpty()) return null;
        // Only the song the edit is for: during a change of song the old title may still be handed over.
        String title = m.getString(MediaMetadata.METADATA_KEY_TITLE);
        if (title != null && playing.title != null && !title.equals(playing.title)) return null;
        MediaMetadata.Builder b = new MediaMetadata.Builder(m);
        if (edit.containsKey(TITLE)) {
            b.putString(MediaMetadata.METADATA_KEY_TITLE, edit.get(TITLE));
            b.putString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE, edit.get(TITLE));
        }
        if (edit.containsKey(ARTIST)) {
            b.putString(MediaMetadata.METADATA_KEY_ARTIST, edit.get(ARTIST));
            b.putString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE, edit.get(ARTIST));
        }
        if (edit.containsKey(ALBUM)) b.putString(MediaMetadata.METADATA_KEY_ALBUM, edit.get(ALBUM));
        if (edit.containsKey(COVER)) {
            Bitmap cover = BitmapFactory.decodeFile(new File(covers, edit.get(COVER)).getPath());
            if (cover != null) {
                b.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, cover);
                b.putBitmap(MediaMetadata.METADATA_KEY_ART, cover);
                b.putBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON, cover);
            }
        }
        return b.build();
    }

    @Override
    public Set entrySet() {
        return Collections.emptySet();
    }

    static byte[] readAll(InputStream in) throws IOException {
        java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
        byte[] b = new byte[16384];
        int n;
        while ((n = in.read(b)) > 0) {
            out.write(b, 0, n);
            if (out.size() > 32 << 20) throw new IOException("that picture is too large");
        }
        return out.toByteArray();
    }

    static String hash(String text) {
        try {
            byte[] d = MessageDigest.getInstance("SHA-1").digest(text.getBytes("UTF-8"));
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < 10; i++) sb.append(String.format("%02x", d[i] & 0xff));
            return sb.toString();
        } catch (Exception e) {
            return Integer.toHexString(text.hashCode());
        }
    }
}
