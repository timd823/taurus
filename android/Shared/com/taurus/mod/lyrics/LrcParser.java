package com.taurus.mod.lyrics;

import java.util.ArrayList;
import java.util.List;

public final class LrcParser {
    private LrcParser() {}

    public static List<LyricLine> parse(String lrc) {
        List<LyricLine> out = new ArrayList<LyricLine>();
        if (lrc == null) return out;
        for (String raw : lrc.split("\r?\n")) {
            String line = raw.trim();
            int pos = 0;
            List<Long> stamps = new ArrayList<Long>();
            while (pos < line.length() && line.charAt(pos) == '[') {
                int end = line.indexOf(']', pos);
                if (end < 0) break;
                long ms = parseStamp(line.substring(pos + 1, end));
                if (ms < 0) break;
                stamps.add(ms);
                pos = end + 1;
            }
            if (stamps.isEmpty()) continue;
            String text = line.substring(pos).trim();
            for (Long ms : stamps) out.add(new LyricLine(ms, text));
        }
        // Stable insertion sort (no Comparator: this toolchain's d8 chokes on javac's bridge methods).
        for (int i = 1; i < out.size(); i++) {
            LyricLine cur = out.get(i);
            int j = i - 1;
            while (j >= 0 && out.get(j).startMs > cur.startMs) {
                out.set(j + 1, out.get(j));
                j--;
            }
            out.set(j + 1, cur);
        }
        return out;
    }

    // "mm:ss", "mm:ss.x", "mm:ss.xx", "mm:ss.xxx"; returns -1 for tags like [ar:Artist].
    static long parseStamp(String s) {
        int colon = s.indexOf(':');
        if (colon <= 0) return -1;
        try {
            long minutes = Long.parseLong(s.substring(0, colon));
            String rest = s.substring(colon + 1);
            String secPart = rest;
            long fracMs = 0;
            int dot = rest.indexOf('.');
            if (dot >= 0) {
                secPart = rest.substring(0, dot);
                String frac = rest.substring(dot + 1);
                if (frac.length() > 3) frac = frac.substring(0, 3);
                while (frac.length() < 3) frac = frac + "0";
                fracMs = Long.parseLong(frac);
            }
            long seconds = Long.parseLong(secPart);
            if (minutes < 0 || seconds < 0 || seconds > 59) return -1;
            return minutes * 60000L + seconds * 1000L + fracMs;
        } catch (NumberFormatException e) {
            return -1;
        }
    }
}
