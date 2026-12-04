package com.taurus.mod.lyrics;

// Just enough JSON to pull one top-level string/boolean/number field out of an LRCLIB response,
// so the client has no org.json dependency and can be tested on a plain JVM.
final class MiniJson {
    private MiniJson() {}

    static String getString(String json, String key) {
        int i = findValueStart(json, key);
        if (i < 0 || json.charAt(i) != '"') return null;
        StringBuilder sb = new StringBuilder();
        for (int p = i + 1; p < json.length(); p++) {
            char c = json.charAt(p);
            if (c == '"') return sb.toString();
            if (c != '\\') {
                sb.append(c);
                continue;
            }
            if (++p >= json.length()) return null;
            char e = json.charAt(p);
            switch (e) {
                case 'n': sb.append('\n'); break;
                case 'r': sb.append('\r'); break;
                case 't': sb.append('\t'); break;
                case 'b': sb.append('\b'); break;
                case 'f': sb.append('\f'); break;
                case 'u':
                    if (p + 4 >= json.length()) return null;
                    sb.append((char) Integer.parseInt(json.substring(p + 1, p + 5), 16));
                    p += 4;
                    break;
                default: sb.append(e);
            }
        }
        return null;
    }

    static boolean getBoolean(String json, String key) {
        int i = findValueStart(json, key);
        return i >= 0 && json.startsWith("true", i);
    }

    private static int findValueStart(String json, String key) {
        String needle = "\"" + key + "\"";
        int depth = 0;
        boolean inString = false;
        for (int p = 0; p < json.length(); p++) {
            char c = json.charAt(p);
            if (inString) {
                if (c == '\\') p++;
                else if (c == '"') inString = false;
                continue;
            }
            if (c == '{' || c == '[') depth++;
            else if (c == '}' || c == ']') depth--;
            else if (c == '"') {
                if (depth == 1 && json.startsWith(needle, p)) {
                    int q = p + needle.length();
                    while (q < json.length() && Character.isWhitespace(json.charAt(q))) q++;
                    if (q < json.length() && json.charAt(q) == ':') {
                        q++;
                        while (q < json.length() && Character.isWhitespace(json.charAt(q))) q++;
                        return q < json.length() ? q : -1;
                    }
                }
                inString = true;
            }
        }
        return -1;
    }
}
