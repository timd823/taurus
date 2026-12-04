package com.taurus.mod.lyrics;

import java.util.List;

// Builds the bytes of Spotify's color-lyrics v3 LyricsWrapperResponse (field numbers read from the
// decompiled proto classes: wrapper{1:lyrics}, lyrics{1:syncType,2:lines,4:provider},
// line{1:startMs,2:endMs,3:words}, provider{1:name,3:displayName}; syncType LINE_SYNCED = 1).
public final class SpotifyLyricsEncoder {
    private SpotifyLyricsEncoder() {}

    public static byte[] encode(List<LyricLine> lines, long durationMs) {
        ProtoWriter lyrics = new ProtoWriter();
        lyrics.varint(1, 1);
        for (int i = 0; i < lines.size(); i++) {
            LyricLine line = lines.get(i);
            long end;
            if (i + 1 < lines.size()) end = lines.get(i + 1).startMs;
            else end = durationMs > line.startMs ? durationMs : line.startMs + 5000;
            ProtoWriter l = new ProtoWriter();
            l.varint(1, line.startMs);
            l.varint(2, end);
            l.string(3, line.text);
            lyrics.message(2, l);
        }
        ProtoWriter provider = new ProtoWriter();
        provider.string(1, "lrclib");
        provider.string(3, "LRCLIB");
        lyrics.message(4, provider);
        return new ProtoWriter().message(1, lyrics).toByteArray();
    }
}
