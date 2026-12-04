package com.taurus.mod.lyrics;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.security.MessageDigest;
import java.util.List;

/**
 * LRC files the user linked to local songs. Spotify turns its own lyrics off for local files before it asks
 * its lyrics service, so these are shown on a page of the mod's (Mod Settings > Lyrics for local songs),
 * as the iOS side does from its own button. One file per song, named after a hash of its spotify:local URI.
 */
public final class LocalLyrics {
    private LocalLyrics() {}

    public static boolean isLocal(String uri) {
        return uri != null && uri.startsWith("spotify:local:");
    }

    /** Keeps the LRC text for the song; throws if it has no timed line. */
    public static void link(File dir, String uri, String lrc) throws IOException {
        if (LrcParser.parse(lrc).isEmpty()) throw new IOException("no timed lines in that file");
        if (!dir.isDirectory() && !dir.mkdirs()) throw new IOException("can't write " + dir);
        FileOutputStream out = new FileOutputStream(file(dir, uri));
        try {
            out.write(lrc.getBytes("UTF-8"));
        } finally {
            out.close();
        }
    }

    public static void unlink(File dir, String uri) {
        File f = file(dir, uri);
        if (f.exists() && !f.delete()) f.deleteOnExit();
    }

    /** The linked lines, or null when the song has none. */
    public static List<LyricLine> lines(File dir, String uri) {
        File f = file(dir, uri);
        if (!f.isFile()) return null;
        try {
            InputStream in = new FileInputStream(f);
            try {
                List<LyricLine> lines = LrcParser.parse(read(in));
                return lines.isEmpty() ? null : lines;
            } finally {
                in.close();
            }
        } catch (IOException e) {
            return null;
        }
    }

    /** Index of the line playing at the position, or -1 before the first. */
    public static int lineAt(List<LyricLine> lines, long positionMs) {
        int at = -1;
        for (int i = 0; i < lines.size(); i++) {
            if (lines.get(i).startMs <= positionMs) at = i;
            else break;
        }
        return at;
    }

    public static String read(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] b = new byte[8192];
        int n;
        while ((n = in.read(b)) > 0) {
            out.write(b, 0, n);
            if (out.size() > 1 << 20) throw new IOException("that file is too large for an LRC file");
        }
        String text = new String(out.toByteArray(), "UTF-8");
        return text.startsWith("﻿") ? text.substring(1) : text;
    }

    static File file(File dir, String uri) {
        return new File(dir, hash(uri) + ".lrc");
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
