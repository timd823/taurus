package com.taurus.mod.lyrics;

import android.util.Log;
import com.taurus.mod.json.Json;
import com.taurus.mod.net.Http;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;

/**
 * A song's lines translated by Gemini on the user's own API key, as on iOS (LyricsTranslation.m): only
 * the lyrics' text and the language go out, to Google's Gemini API. The answer goes into the translation
 * field of Spotify's lyrics response, which Spotify's own lyrics view shows. A song is asked once per
 * language and launch.
 */
public final class Translator {
    private static final String ENDPOINT =
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent";
    private static final String TAG = "Taurus";
    private static final int KEPT = 40;
    private static final ExecutorService POOL = Executors.newSingleThreadExecutor();
    private static final Map<String, FutureTask<List<String>>> asked = new LinkedHashMap<String, FutureTask<List<String>>>();

    private static volatile boolean on;
    private static volatile String key;
    private static volatile String language = "en";

    private Translator() {}

    public static void configure(boolean enabled, String apiKey, String languageTag) {
        on = enabled;
        key = apiKey == null ? null : apiKey.trim();
        language = languageTag == null || languageTag.trim().isEmpty() ? Locale.getDefault().getLanguage() : languageTag.trim();
    }

    public static boolean active() {
        return on && key != null && !key.isEmpty();
    }

    public static String language() {
        return language;
    }

    /** One translation per line, or null when none came within waitMs (the request goes on for next time). */
    public static List<String> translate(String trackId, List<String> lines, long waitMs) {
        if (!active() || lines == null || lines.isEmpty()) return null;
        String memo = trackId + "|" + language + "|" + lines.size();
        FutureTask<List<String>> task;
        synchronized (asked) {
            task = asked.get(memo);
            if (task != null && task.isDone()) {
                try {
                    if (task.get() == null) task = null;   // it failed: ask again
                } catch (Throwable failed) {
                    task = null;
                }
            }
            if (task == null) {
                task = new FutureTask<List<String>>(new Ask(new ArrayList<String>(lines), language, key));
                asked.put(memo, task);
                if (asked.size() > KEPT) asked.remove(asked.keySet().iterator().next());
                POOL.execute(task);
            }
        }
        try {
            return task.get(waitMs, TimeUnit.MILLISECONDS);
        } catch (Throwable notYet) {
            return null;
        }
    }

    /** The request body Gemini is sent, as on iOS. Package-visible for the tests. */
    static String body(List<String> texts, String languageTag, boolean thinkingLow) {
        String name = new Locale(languageTag).getDisplayName(Locale.ENGLISH);
        if (name == null || name.isEmpty()) name = languageTag;
        StringBuilder input = new StringBuilder("[");
        for (int i = 0; i < texts.size(); i++) {
            if (i > 0) input.append(',');
            input.append(Json.quote(texts.get(i)));
        }
        input.append(']');
        String prompt = "Translate the lines of this song into " + name + ". Answer with a JSON array of exactly "
                + texts.size() + " strings, one per input line and in the same order. Translate the meaning naturally, "
                + "keep each line short like a lyric, and keep an empty line empty. A line already in " + name
                + " stays as it is.\n\n" + input;
        StringBuilder safety = new StringBuilder("[");
        String[] categories = {"HARM_CATEGORY_HARASSMENT", "HARM_CATEGORY_HATE_SPEECH", "HARM_CATEGORY_SEXUALLY_EXPLICIT",
                "HARM_CATEGORY_DANGEROUS_CONTENT"};
        for (int i = 0; i < categories.length; i++) {
            if (i > 0) safety.append(',');
            safety.append("{\"category\":\"").append(categories[i]).append("\",\"threshold\":\"BLOCK_NONE\"}");
        }
        safety.append(']');
        return "{\"contents\":[{\"parts\":[{\"text\":" + Json.quote(prompt) + "}]}],"
                + "\"safetySettings\":" + safety + ","
                + "\"generationConfig\":{\"responseMimeType\":\"application/json\","
                + "\"responseSchema\":{\"type\":\"ARRAY\",\"items\":{\"type\":\"STRING\"}}"
                + (thinkingLow ? ",\"thinkingConfig\":{\"thinkingLevel\":\"low\"}" : "") + "}}";
    }

    /** The translations in Gemini's reply when it has exactly `count` of them, else null. */
    static List<String> read(String reply, int count) {
        Object root = Json.tryParse(reply);
        Object parsed = Json.tryParse(Json.str(root, "candidates", "0", "content", "parts", "0", "text"));
        if (!(parsed instanceof List) || ((List<?>) parsed).size() != count) return null;
        List<String> out = new ArrayList<String>();
        for (Object o : (List<?>) parsed) out.add(o instanceof String ? (String) o : "");
        return out;
    }

    private static final class Ask implements Callable<List<String>> {
        private final List<String> lines;
        private final String language;
        private final String key;

        Ask(List<String> lines, String language, String key) {
            this.lines = lines;
            this.language = language;
            this.key = key;
        }

        @Override
        public List<String> call() {
            // ♪ lines and empty ones go as empty lines and come back as they were.
            List<String> texts = new ArrayList<String>();
            for (String l : lines) texts.add(l == null || l.equals("♪") ? "" : l);
            Map<String, String> headers = new HashMap<String, String>();
            headers.put("Content-Type", "application/json");
            headers.put("x-goog-api-key", key);
            Object[] r = Http.post(ENDPOINT, headers, body(texts, language, true), 60000);
            if (r != null && ((Integer) r[0]) == 400) {
                // a model behind gemini-flash-latest that does not know the thinking level still translates
                r = Http.post(ENDPOINT, headers, body(texts, language, false), 60000);
            }
            List<String> out = r == null || ((Integer) r[0]) != 200 ? null : read((String) r[1], texts.size());
            if (out == null) {
                Log.w(TAG, "gemini: no translation (" + (r == null ? "unreachable" : "status " + r[0]) + ")");
                return null;
            }
            for (int i = 0; i < out.size(); i++) if (texts.get(i).isEmpty()) out.set(i, lines.get(i) == null ? "" : lines.get(i));
            Log.i(TAG, "gemini: " + out.size() + " lines into " + language);
            return out;
        }
    }
}
