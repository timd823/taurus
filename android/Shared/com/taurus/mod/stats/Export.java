package com.taurus.mod.stats;

import com.taurus.mod.json.Json;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/**
 * Spotify's own data export (Account privacy > Download your data), either shape:
 *   StreamingHistory_music_*.json      [{endTime "2024-05-01 12:34", artistName, trackName, msPlayed}]
 *   Streaming_History_Audio_*.json     [{ts "2024-05-01T12:34:56Z", ms_played, master_metadata_track_name,
 *   (and the older endsong_*.json)      master_metadata_album_artist_name, master_metadata_album_album_name,
 *                                        spotify_track_uri}]
 * Podcasts and plays under 30 s are left out, as on iOS.
 */
public final class Export {
    private Export() {}

    /** The plays in one JSON file; null when it is not one of the export's shapes. */
    public static List<Play> plays(String json) {
        Object root = Json.tryParse(json);
        if (!(root instanceof List)) return null;
        List<Play> out = new ArrayList<Play>();
        boolean recognised = false;
        for (Object o : (List<?>) root) {
            if (!(o instanceof Map)) continue;
            Map<?, ?> m = (Map<?, ?>) o;
            if (m.containsKey("ts") && m.containsKey("ms_played")) {
                recognised = true;
                String title = Json.str(m, "master_metadata_track_name");
                if (title == null) continue;   // an episode, an audiobook or nothing
                long ms = Json.num(m, 0, "ms_played");
                long end = parseTime(Json.str(m, "ts"));
                if (ms < 30000 || end <= 0) continue;
                out.add(new Play(end, ms, Json.str(m, "spotify_track_uri"), title,
                        Json.str(m, "master_metadata_album_artist_name"), Json.str(m, "master_metadata_album_album_name")));
            } else if (m.containsKey("endTime") && m.containsKey("msPlayed")) {
                recognised = true;
                String title = Json.str(m, "trackName");
                long ms = Json.num(m, 0, "msPlayed");
                long end = parseTime(Json.str(m, "endTime"));
                if (title == null || ms < 30000 || end <= 0) continue;
                out.add(new Play(end, ms, "", title, Json.str(m, "artistName"), ""));
            }
        }
        return recognised || ((List<?>) root).isEmpty() ? out : null;
    }

    /** The .json files inside a zip (the export as Spotify mails it), each as text. */
    public static List<String> jsonFilesInZip(InputStream in) throws IOException {
        List<String> out = new ArrayList<String>();
        ZipInputStream zip = new ZipInputStream(in);
        ZipEntry e;
        while ((e = zip.getNextEntry()) != null) {
            if (e.isDirectory() || !e.getName().toLowerCase().endsWith(".json")) continue;
            ByteArrayOutputStream buf = new ByteArrayOutputStream();
            byte[] b = new byte[16384];
            int n;
            while ((n = zip.read(b)) > 0) buf.write(b, 0, n);
            out.add(new String(buf.toByteArray(), "UTF-8"));
        }
        return out;
    }

    /** "2024-05-01T12:34:56Z" or "2024-05-01 12:34", both UTC, as Unix seconds; 0 when unreadable. */
    static long parseTime(String t) {
        if (t == null || t.length() < 16) return 0;
        try {
            int y = Integer.parseInt(t.substring(0, 4));
            int mo = Integer.parseInt(t.substring(5, 7));
            int d = Integer.parseInt(t.substring(8, 10));
            int h = Integer.parseInt(t.substring(11, 13));
            int mi = Integer.parseInt(t.substring(14, 16));
            int s = t.length() >= 19 && t.charAt(16) == ':' ? Integer.parseInt(t.substring(17, 19)) : 0;
            return daysFromCivil(y, mo, d) * 86400L + h * 3600L + mi * 60L + s;
        } catch (RuntimeException e) {
            return 0;
        }
    }

    // Howard Hinnant's days_from_civil: days since 1970-01-01 in the proleptic Gregorian calendar.
    static long daysFromCivil(int y, int m, int d) {
        y -= m <= 2 ? 1 : 0;
        long era = (y >= 0 ? y : y - 399) / 400;
        long yoe = y - era * 400;
        long doy = (153L * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
        long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        return era * 146097 + doe - 719468;
    }
}
