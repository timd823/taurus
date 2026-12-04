package com.taurus.mod.concerts;

import com.taurus.mod.json.Json;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLDecoder;
import java.net.URLEncoder;
import java.text.Normalizer;
import java.text.ParseException;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Upcoming concerts of an artist with no account and no key, as on iOS (Shared/Concerts/Concerts.m): the
 * artist is found on Songkick's public search page (its slug must be this very name), then the events are
 * read from the structured data (JSON-LD) of its calendar page. If Songkick does not answer at all,
 * Bandsintown's events endpoint is tried. Blocking: call it off the main thread.
 */
public final class Concerts {
    static final String SONGKICK = "https://www.songkick.com";
    static final String BANDSINTOWN = "https://rest.bandsintown.com/artists/";
    static final String APP_ID = "taurus-spotify-mod";
    // Songkick's pages answer a browser; a bare app agent is often turned away.
    static final String BROWSER = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) "
            + "Chrome/124.0 Mobile Safari/537.36";
    static final long KEPT_MS = 6 * 3600 * 1000L;
    static final long PAST_GRACE_MS = 6 * 3600 * 1000L;
    static final long REFUSED_WAIT_MS = 10 * 60 * 1000L;

    private static final Pattern ARTIST_LINK = Pattern.compile("/artists/(\\d+)-([A-Za-z0-9%_\\-]+)");
    private static final Pattern LD_JSON = Pattern.compile(
            "<script[^>]*application/ld\\+json[^>]*>(.*?)</script>", Pattern.DOTALL | Pattern.CASE_INSENSITIVE);

    private static final Map<String, Object[]> kept = new HashMap<String, Object[]>();
    private static long refusedUntil;

    private Concerts() {}

    /** One concert; the date is the venue's clock read as UTC, so formatting it in UTC shows it as written. */
    public static final class Concert {
        public String id;
        public String title;
        public String venue;
        public String city;
        public String country;
        public String ticketUrl;
        public long date;
        public boolean hasTime;
    }

    /** The artist's upcoming concerts, soonest first; empty when there are none or nobody answered. */
    public static List<Concert> fetch(String artistName) {
        String key = normalized(artistName == null ? "" : artistName);
        long now = System.currentTimeMillis();
        synchronized (kept) {
            if (key.isEmpty() || now < refusedUntil) return Collections.emptyList();
            Object[] hit = kept.get(key);
            if (hit != null && now - (Long) hit[0] < KEPT_MS) return castList(hit[1]);
        }
        List<Concert> list = fromSongkick(artistName, key);
        if (list == null) list = fromBandsintown(artistName, key);
        if (list == null) return Collections.emptyList();
        synchronized (kept) {
            kept.put(key, new Object[] {now, list});
        }
        return list;
    }

    @SuppressWarnings("unchecked")
    private static List<Concert> castList(Object o) {
        return (List<Concert>) o;
    }

    private static void refused() {
        synchronized (kept) {
            refusedUntil = System.currentTimeMillis() + REFUSED_WAIT_MS;
        }
    }

    /** Null when Songkick didn't answer (so Bandsintown is tried), else the list (maybe empty). */
    private static List<Concert> fromSongkick(String artistName, String key) {
        Object[] search = get(SONGKICK + "/search?query=" + escape(artistName) + "&type=artists", true);
        int status = (Integer) search[0];
        if (status == 429) {
            refused();
            return Collections.emptyList();
        }
        if (status != 200 || search[1] == null) return null;
        String path = artistPath((String) search[1], key);
        if (path == null) return new ArrayList<Concert>();
        Object[] page = get(SONGKICK + path + "/calendar", true);
        if ((Integer) page[0] != 200 || page[1] == null) return Collections.emptyList();
        List<Map<?, ?>> events = eventsIn((String) page[1]);
        List<Concert> list = new ArrayList<Concert>();
        for (Map<?, ?> e : events) {
            Concert c = fromLD(e);
            if (c != null) list.add(c);
        }
        return tidy(list, System.currentTimeMillis());
    }

    private static List<Concert> fromBandsintown(String artistName, String key) {
        String name = escape(artistName.replace("/", "%2F").replace("?", "%3F"));
        Object[] artist = get(BANDSINTOWN + name + "?app_id=" + APP_ID, false);
        int status = (Integer) artist[0];
        if (status == 401 || status == 403 || status == 429) {
            refused();
            return Collections.emptyList();
        }
        Object root = Json.tryParse((String) artist[1]);
        String found = s(root, "name");
        if (status != 200 || found == null || !normalized(found).equals(key)) return Collections.emptyList();
        Object[] events = get(BANDSINTOWN + name + "/events?app_id=" + APP_ID + "&date=upcoming", false);
        List<?> all = Json.list(Json.tryParse((String) events[1]));
        List<Concert> list = new ArrayList<Concert>();
        if ((Integer) events[0] == 200 && all != null) {
            for (Object e : all) {
                Concert c = fromBandsintownEvent(e);
                if (c != null) list.add(c);
            }
        }
        return tidy(list, System.currentTimeMillis());
    }

    // --- parsing (package-visible for the tests) --------------------------------------------------

    /** A name as two spellings of one artist compare: no case, accents, spaces or punctuation. */
    public static String normalized(String name) {
        String folded = Normalizer.normalize(name, Normalizer.Form.NFKD).toLowerCase(Locale.ROOT);
        StringBuilder kept = new StringBuilder();
        for (int i = 0; i < folded.length(); ) {
            int cp = folded.codePointAt(i);
            if (Character.isLetterOrDigit(cp)) kept.appendCodePoint(cp);
            i += Character.charCount(cp);
        }
        return kept.toString();
    }

    /** The artist page's path ("/artists/1234-rosalia") whose slug is this very name, or null. */
    public static String artistPath(String html, String key) {
        Matcher m = ARTIST_LINK.matcher(html);
        while (m.find()) {
            String slug;
            try {
                slug = URLDecoder.decode(m.group(2), "UTF-8");
            } catch (Exception e) {
                slug = m.group(2);
            }
            if (normalized(slug).equals(key)) return "/artists/" + m.group(1) + "-" + m.group(2);
        }
        return null;
    }

    /** Every event the page describes in its structured data, however the blocks are nested. */
    public static List<Map<?, ?>> eventsIn(String html) {
        List<Map<?, ?>> out = new ArrayList<Map<?, ?>>();
        Matcher m = LD_JSON.matcher(html);
        while (m.find()) collect(Json.tryParse(m.group(1).trim()), out);
        return out;
    }

    private static void collect(Object node, List<Map<?, ?>> out) {
        if (node instanceof List) {
            for (Object item : (List<?>) node) collect(item, out);
        } else if (node instanceof Map) {
            Map<?, ?> map = (Map<?, ?>) node;
            Object type = map.get("@type");
            String kind = type instanceof List ? String.valueOf(type) : type instanceof String ? (String) type : "";
            if (kind.contains("Event")) out.add(map);
            if (map.get("@graph") instanceof List) collect(map.get("@graph"), out);
        }
    }

    public static Concert fromLD(Map<?, ?> event) {
        String status = s(event, "eventStatus");
        if (status != null && status.contains("Cancel")) return null;
        String start = s(event, "startDate");
        if (start != null && start.length() == 10) start = start + "T00:00:00";
        Concert c = new Concert();
        if (!venueClock(start, c)) return null;
        Object place = event.get("location");
        Object venue = place instanceof List && !((List<?>) place).isEmpty() ? ((List<?>) place).get(0) : place;
        Object address = Json.at(venue, "address");
        Object country = Json.at(address, "addressCountry");
        String link = s(event, "url");
        c.id = link != null ? link : s(event, "name") + "|" + start;
        c.title = s(event, "name");
        c.venue = s(venue, "name");
        c.city = s(address, "addressLocality");
        c.country = country instanceof String ? (String) country : s(country, "name");
        String ticket = null;
        Object offers = event.get("offers");
        List<?> offerList = offers instanceof List ? (List<?>) offers
                : offers != null ? Collections.singletonList(offers) : Collections.emptyList();
        for (Object offer : offerList) {
            ticket = s(offer, "url");
            if (ticket != null) break;
        }
        c.ticketUrl = ticket != null ? ticket : link;
        return c;
    }

    /** A non-empty string at the key, else null. */
    static String s(Object root, String key) {
        String v = Json.str(root, key);
        return v == null || v.isEmpty() ? null : v;
    }

    static Concert fromBandsintownEvent(Object event) {
        String start = s(event, "starts_at");
        if (start == null) start = s(event, "datetime");
        Concert c = new Concert();
        if (!venueClock(start, c)) return null;
        Object venue = Json.at(event, "venue");
        c.id = s(event, "id");
        c.title = s(event, "title");
        c.venue = s(venue, "name");
        c.city = s(venue, "city");
        c.country = s(venue, "country");
        String link = null;
        List<?> offers = Json.list(event, "offers");
        if (offers != null) {
            for (Object offer : offers) {
                link = s(offer, "url");
                if (link != null) break;
            }
        }
        c.ticketUrl = link != null ? link : s(event, "url");
        return c;
    }

    /** "2026-11-05T20:00:00" is the venue's own clock with no zone: read as UTC so it shows as written. */
    static boolean venueClock(String text, Concert into) {
        if (text == null || text.length() < 19) return false;
        String clean = text.substring(0, 19);
        SimpleDateFormat f = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US);
        f.setTimeZone(TimeZone.getTimeZone("UTC"));
        try {
            into.date = f.parse(clean).getTime();
        } catch (ParseException e) {
            return false;
        }
        into.hasTime = !clean.endsWith("T00:00:00");
        return true;
    }

    /** Past events out, repeats out, soonest first. */
    public static List<Concert> tidy(List<Concert> all, long now) {
        List<Concert> list = new ArrayList<Concert>();
        Set<String> seen = new HashSet<String>();
        for (Concert c : all) {
            if (c.date < now - PAST_GRACE_MS) continue;
            if (c.id != null && !seen.add(c.id)) continue;
            list.add(c);
        }
        // Insertion sort, stable: a Comparator<Concert> would get a javac bridge method, which this d8 rejects.
        for (int i = 1; i < list.size(); i++) {
            Concert cur = list.get(i);
            int j = i - 1;
            while (j >= 0 && list.get(j).date > cur.date) {
                list.set(j + 1, list.get(j));
                j--;
            }
            list.set(j + 1, cur);
        }
        return list;
    }

    // --- network -----------------------------------------------------------------------------------

    private static String escape(String text) {
        try {
            return URLEncoder.encode(text, "UTF-8").replace("+", "%20");
        } catch (Exception e) {
            return text;
        }
    }

    /** {status, body}; status 0 when nothing came back. */
    private static Object[] get(String url, boolean html) {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(15000);
            c.setReadTimeout(15000);
            c.setRequestProperty("User-Agent", html ? BROWSER : "Taurus-Android (upcoming concerts)");
            c.setRequestProperty("Accept", html ? "text/html,application/xhtml+xml" : "application/json");
            c.setRequestProperty("Accept-Language", "en");
            int code = c.getResponseCode();
            if (code < 200 || code >= 300) return new Object[] {code, null};
            InputStream in = c.getInputStream();
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] b = new byte[16384];
            int n;
            while ((n = in.read(b)) > 0) out.write(b, 0, n);
            in.close();
            return new Object[] {code, new String(out.toByteArray(), "UTF-8")};
        } catch (Throwable t) {
            return new Object[] {0, null};
        } finally {
            if (c != null) c.disconnect();
        }
    }
}
