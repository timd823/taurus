import com.taurus.mod.json.Json;
import com.taurus.mod.lyrics.Meanings;
import java.util.ArrayList;
import java.util.List;

public final class MeaningsTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    public static void main(String[] a) {
        check(Meanings.bareTitle("Song (feat. X) - Remastered 2011").equals("Song"), "bare title");
        check(Meanings.folded("Don’t Stop  Me—Now!").equals("dont stop me now"), "folded");
        String search = "{\"response\":{\"sections\":[{\"hits\":[{\"result\":{\"id\":1,\"title\":\"Song (Live)\",\"artist_names\":\"Other\"}},"
                + "{\"result\":{\"id\":42,\"title\":\"Song\",\"artist_names\":\"Artist & Friend\"}}]}]}}";
        check("42".equals(Meanings.songIn(Json.parse(search), "Song - Remastered", "Artist, Friend")), "the hit by the artist");
        check(Meanings.songIn(Json.parse(search), "Other song", "Artist") == null, "no title: none");
        String referents = "{\"response\":{\"next_page\":null,\"referents\":["
                + "{\"is_description\":true,\"fragment\":\"Song\",\"annotations\":[{\"body\":{\"plain\":\"About\"}}]},"
                + "{\"fragment\":\"line one\",\"url\":\"https://g/r1\",\"annotations\":[{\"verified\":true,\"body\":{\"plain\":\" artist says \"}},"
                + "{\"state\":\"accepted\",\"share_url\":\"https://g/a2\",\"body\":{\"plain\":\"editors say\"}},"
                + "{\"state\":\"rejected\",\"body\":{\"plain\":\"no\"}},{\"deleted\":true,\"body\":{\"plain\":\"gone\"}}]},"
                + "{\"fragment\":\"line two\",\"annotations\":[{\"state\":\"pending\",\"body\":{\"plain\":\"someone says\"}}]}]}}";
        List<Meanings.Meaning> list = new ArrayList<Meanings.Meaning>();
        Meanings.addMeanings(Json.parse(referents), list);
        check(list.size() == 3, "description, rejected and deleted left out (" + list.size() + ")");
        check(list.get(0).author == Meanings.BY_ARTIST && list.get(0).body.equals("artist says")
                && "https://g/r1".equals(list.get(0).url), "verified: the artist, referent link");
        check(list.get(1).author == Meanings.BY_EDITORS && "https://g/a2".equals(list.get(1).url), "accepted: editors, share link");
        check(list.get(2).author == Meanings.BY_COMMUNITY, "the rest: community");
        if (fails > 0) throw new AssertionError(fails + " failed");
    }
}
