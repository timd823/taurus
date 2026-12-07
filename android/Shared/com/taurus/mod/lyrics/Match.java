package com.taurus.mod.lyrics;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * Whether a search result is the track, as on iOS (QQMusic.m): titles and artists compared with
 * everything but letters and digits dropped, lowercase, and the lead artist alone ("A feat. B" is A).
 */
public final class Match {
    private Match() {}

    /** Letters and digits alone, lowercase: "Don't Stop (Remix)" is "dontstopremix". */
    public static String key(String text) {
        if (text == null) return "";
        StringBuilder sb = new StringBuilder();
        String lower = text.toLowerCase(Locale.ROOT);
        for (int i = 0; i < lower.length(); i++) {
            char c = lower.charAt(i);
            if (Character.isLetterOrDigit(c)) sb.append(c);
        }
        return sb.toString();
    }

    /** "A feat. B" is A. */
    public static String lead(String artist) {
        if (artist == null) return "";
        int at = artist.toLowerCase(Locale.ROOT).indexOf(" feat");
        return at < 0 ? artist : artist.substring(0, at);
    }

    /** Whether a credited name is the track's lead artist, either way round contained. */
    public static boolean sameArtist(String credited, String artist) {
        String name = key(credited);
        String lead = key(lead(artist));
        return !name.isEmpty() && !lead.isEmpty() && (name.contains(lead) || lead.contains(name));
    }

    /** Lines whose words are spread over each line's time, for sources timed by the line only. */
    public static List<Lyrics.Line> lineTimed(List<long[]> times, List<String> texts) {
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        for (int i = 0; i < times.size(); i++) {
            String text = texts.get(i) == null ? "" : texts.get(i).trim();
            if (text.isEmpty()) continue;
            long start = times.get(i)[0];
            long end = Math.max(times.get(i)[1], start + 1);
            lines.add(new Lyrics.Line(start, end, text, null));
        }
        return lines;
    }
}
