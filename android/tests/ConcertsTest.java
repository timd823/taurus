import com.taurus.mod.concerts.Concerts;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

public final class ConcertsTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    public static void main(String[] a) {
        check(Concerts.normalized("Rosalía").equals("rosalia"), "accents fold");
        check(Concerts.normalized("Florence + the Machine").equals("florencethemachine"), "spaces and punctuation drop");

        String search = "<a href=\"/artists/111-rosalia-tribute\">x</a><a href=\"/artists/2222-rosal%C3%ADa\">Rosalía</a>"
                + "<a href=\"/artists/333-rosalia\">";
        check("/artists/2222-rosal%C3%ADa".equals(Concerts.artistPath(search, "rosalia")), "first slug that is the name");
        check(Concerts.artistPath(search, "bjork") == null, "no namesake: none");

        String calendar = "<html><script type=\"application/ld+json\">[{\"@type\":\"MusicEvent\",\"name\":\"Rosalía at Arena\","
                + "\"startDate\":\"2099-06-01T20:00:00\",\"url\":\"https://sk/e/1\",\"location\":{\"name\":\"Arena\","
                + "\"address\":{\"addressLocality\":\"Berlin\",\"addressCountry\":\"Germany\"}},"
                + "\"offers\":[{\"url\":\"https://tickets/1\"}]},"
                + "{\"@type\":\"MusicEvent\",\"name\":\"Cancelled\",\"eventStatus\":\"https://schema.org/EventCancelled\","
                + "\"startDate\":\"2099-05-01T20:00:00\"}]</script>"
                + "<script type=\"application/ld+json\">{\"@graph\":[{\"@type\":[\"Event\",\"MusicEvent\"],\"name\":\"Fest\","
                + "\"startDate\":\"2099-03-02\",\"location\":[{\"name\":\"Park\",\"address\":{\"addressLocality\":\"Paris\","
                + "\"addressCountry\":{\"name\":\"France\"}}}]},"
                + "{\"@type\":\"MusicEvent\",\"name\":\"Old\",\"startDate\":\"2001-01-01T20:00:00\",\"url\":\"https://sk/e/old\"}]}"
                + "</script></html>";
        List<Map<?, ?>> events = Concerts.eventsIn(calendar);
        check(events.size() == 4, "every event found, nested ones too (" + events.size() + ")");
        List<Concerts.Concert> all = new ArrayList<Concerts.Concert>();
        for (Map<?, ?> e : events) {
            Concerts.Concert c = Concerts.fromLD(e);
            if (c != null) all.add(c);
        }
        check(all.size() == 3, "cancelled dropped");
        List<Concerts.Concert> list = Concerts.tidy(all, System.currentTimeMillis());
        check(list.size() == 2, "past dropped");
        Concerts.Concert fest = list.get(0);
        Concerts.Concert arena = list.get(1);
        check("Fest".equals(fest.title) && "Paris".equals(fest.city) && "France".equals(fest.country) && !fest.hasTime,
                "soonest first, date only, country as object");
        check("Arena".equals(arena.venue) && "Berlin".equals(arena.city) && arena.hasTime
                && "https://tickets/1".equals(arena.ticketUrl), "venue, city, time, ticket link");
        if (fails > 0) throw new AssertionError(fails + " failed");
    }
}
