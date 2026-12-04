import com.taurus.mod.json.Json;
import com.taurus.mod.player.Track;
import com.taurus.mod.stats.Export;
import com.taurus.mod.stats.Play;
import com.taurus.mod.stats.PlayLog;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

public final class StatsTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    public static void main(String[] a) throws Exception {
        // JSON reader
        Object j = Json.parse("{\"a\":[1,2.5,{\"b\":\"x\\u00e9\\n\"}],\"t\":true,\"n\":null,\"neg\":-3e2}");
        check(Json.num(j, 0, "a", "0") == 1, "json int");
        check("xé\n".equals(Json.str(j, "a", "2", "b")), "json string escapes");
        check(Boolean.TRUE.equals(Json.at(j, "t")) && Json.at(j, "n") == null, "json literals");
        check(Json.num(j, 0, "neg") == -300, "json exponent");
        check(Json.tryParse("{\"a\":") == null && Json.tryParse("[1] x") == null, "json rejects broken input");
        check(Json.parse(Json.quote("q\"\\\t")).equals("q\"\\\t"), "json quote round trip");

        // time
        check(Export.class != null, "export loads");

        // counting rule
        check(Play.counts(30000, 200000) && !Play.counts(29000, 200000), "30 s counts");
        check(Play.counts(20000, 40000) && !Play.counts(19000, 40000), "half of a short track counts");

        // both export shapes
        String basic = "[{\"endTime\":\"2024-05-01 12:34\",\"artistName\":\"Artist A\",\"trackName\":\"Song 1\",\"msPlayed\":180000},"
                + "{\"endTime\":\"2024-05-01 12:40\",\"artistName\":\"Artist A\",\"trackName\":\"Skipped\",\"msPlayed\":5000}]";
        List<Play> b = Export.plays(basic);
        check(b != null && b.size() == 1, "basic export: short play left out");
        check(b != null && b.get(0).end == 1714566840L, "basic export: endTime is UTC Unix seconds");
        String ext = "[{\"ts\":\"2024-05-01T12:34:56Z\",\"ms_played\":200000,\"master_metadata_track_name\":\"Song 1\","
                + "\"master_metadata_album_artist_name\":\"Artist A\",\"master_metadata_album_album_name\":\"Album X\","
                + "\"spotify_track_uri\":\"spotify:track:abc\"},"
                + "{\"ts\":\"2024-05-02T08:00:00Z\",\"ms_played\":900000,\"master_metadata_track_name\":null,\"episode_name\":\"Pod\"}]";
        List<Play> e = Export.plays(ext);
        check(e != null && e.size() == 1 && e.get(0).end == 1714566896L, "extended export: podcast left out, ts read");
        check(e != null && "Album X".equals(e.get(0).album) && "spotify:track:abc".equals(e.get(0).uri), "extended export fields");
        check(Export.plays("{\"x\":1}") == null && Export.plays("[{\"x\":1}]") == null, "not an export: null");

        // zip
        ByteArrayOutputStream zbytes = new ByteArrayOutputStream();
        ZipOutputStream z = new ZipOutputStream(zbytes);
        z.putNextEntry(new ZipEntry("Spotify Account Data/StreamingHistory_music_0.json"));
        z.write(basic.getBytes("UTF-8"));
        z.putNextEntry(new ZipEntry("Spotify Account Data/ReadMeFirst.pdf"));
        z.write(new byte[] {1, 2, 3});
        z.close();
        List<String> files = Export.jsonFilesInZip(new ByteArrayInputStream(zbytes.toByteArray()));
        check(files.size() == 1 && files.get(0).equals(basic), "zip: only the json files");

        // log: record, merge without duplicates, reload from disk
        File f = File.createTempFile("plays", ".tsv");
        f.delete();
        PlayLog log = new PlayLog(f);
        log.record(new Play(1714566900L, 170000, "spotify:track:abc", "Song 1", "Artist A", "Album X"));
        int added = log.merge(b);
        check(added == 0, "merge: same song within 90 s is the same play");
        added = log.merge(e);
        check(added == 0, "merge: extended copy of it is the same play too");
        log.merge(java.util.Arrays.asList(new Play(1714600000L, 60000, "", "Song 2", "Artist B", "Album Y"),
                new Play(1714700000L, 61000, "", "Song 2", "Artist B", "Album Y"),
                new Play(1714800000L, 62000, "", "Song 3", "Artist B", "Album Y")));
        PlayLog again = new PlayLog(f);
        check(again.plays().size() == 4, "log reloads from disk (" + again.plays().size() + ")");

        PlayLog.Stats s = PlayLog.since(again.plays(), 0, 2);
        check(s.plays == 4 && s.ms == 170000 + 60000 + 61000 + 62000, "totals");
        check(s.tracks.size() == 2 && s.tracks.get(0).name.equals("Song 2") && s.tracks.get(0).plays == 2, "top tracks ordered");
        check(s.artists.get(0).name.equals("Artist B") && s.artists.get(0).plays == 3, "top artists ordered");
        check(s.albums.get(0).name.equals("Album Y"), "top albums ordered");
        PlayLog.Stats recent = PlayLog.since(again.plays(), 1714650000L, 10);
        check(recent.plays == 2, "period cut");
        again.erase();
        check(!f.exists() && again.plays().isEmpty(), "erase");

        // track from ContextTrack metadata
        Map<String, String> meta = new HashMap<String, String>();
        meta.put("title", "T");
        meta.put("artist_uri", "spotify:artist:1");
        meta.put("artist_name", "One");
        meta.put("artist_uri:1", "spotify:artist:2");
        meta.put("artist_name:1", "Two");
        meta.put("duration", "215000");
        Track t = Track.fromMetadata("spotify:track:x", meta);
        check(t.artistUris.size() == 2 && t.artistNames.get(1).equals("Two") && t.durationMs == 215000, "track metadata");
        check(t.isMusic() && !Track.fromMetadata("spotify:episode:y", meta).isMusic(), "music vs episode");

        if (fails > 0) {
            System.out.println(fails + " FAILED");
            System.exit(1);
        }
        System.out.println("all passed");
    }
}
