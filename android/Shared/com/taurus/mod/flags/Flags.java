package com.taurus.mod.flags;

import android.content.SharedPreferences;
import java.lang.reflect.Method;
import java.util.AbstractMap;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Spotify's remote-config booleans: forced by Ad Block and Hide upsells, overridden from the flags page.
 *
 * Spotify reads each boolean through a property parser that patch_flags.py hooks: before answering, the
 * parser calls {@link #gate}.put(key, inCodeDefault). This records the key (so the flags page can list
 * every flag the running app asked for) and answers the value to force, or null for Spotify's own.
 * Keys are "component:property", e.g. "android-libs-marquee:enable_marquee". Overrides are stored in
 * the mod's preferences as "flag." + key, so backup, restore and reset cover them; like every switch
 * they apply at the next start.
 */
public final class Flags extends AbstractMap {
    public static final String PREFIX = "flag.";

    /** Read by the patched parsers; null leaves every flag to Spotify. */
    public static Map gate;
    /** The parser that answered last, kept by the patch so the page can read a flag's live value. */
    public static Object parser;

    // Ad Block: EeveeSpotify's iOS list (ad on app open, leave-behinds, sponsored context), mapped to the
    // flags this Android build has, plus the marquee (a full-screen new-release ad).
    static final String[] AD_FLAGS = {
        "android-ad-on-app-open:core_fetch_enabled",
        "android-ad-on-app-open:page_enabled",
        "android-ad-on-app-open:page_injection_during_startup_enabled",
        "android-ad-on-app-open:cta_card_enabled",
        "android-libs-marquee:enable_marquee",
        "android-libs-marquee:enable_compose_marquee_overlay",
        "android-nowplaying-scroll-registration:unified_leavebehind_npv_scroll_music_enabled",
        "android-nowplaying-scroll-registration:unified_leavebehind_npv_scroll_podcast_enabled",
        "android-libs-nowplaying-scroll-widgets-podcast-sponsors:music_npv_leavebehinds_enabled",
        "android-embeddedadplaylist:use_unified_leavebehind_fetch",
        "android-libs-ads-common:enable_ads_connect_state_observer",
        "android-adsdisplay-productssponsorship:enable_sponsored_playlist_horizontal_video",
    };

    // Hide upsells: every flag of this build that turns a Premium prompt on.
    static final String[] UPSELL_FLAGS = {
        "android-content-windowing-flags:enable_track_preview_upsell",
        "android-context-menu:premium_upsell_panel_enabled",
        "android-feature-bluejay:schedule_chip_capped_upsell_enabled",
        "android-feature-login:enable_post_signup_premium_upsell_v1",
        "android-feature-search:gated_content_custom_upsell_enabled",
        "android-libs-endless-feed:enable_premium_upsell_dialog",
        "android-libs-nowplaying-video-first-mode:enable_contextual_shuffle_upsell",
        "android-libs-nowplaying-video-first-mode:mftplus_show_upsell_skip_next_limit",
        "android-libs-social-listening:enable_jam_upsell_in_context_menu_item",
        "android-liveroom-preview-ended-events-service:preview_ended_upsell_enabled",
        "android-membership-upsell:membership_upsell_enabled",
        "android-nowplaying-scroll-registration:enable_membership_upsell_in_about_card",
        "android-quality-settings:gbb_upsells_enabled",
        "android-videorecommendation-entrypointsconfigimpl:enable_music_video_time_cap_upsell_for_video_first_search_results",
        "pigeon-upsell:should_show_pigeon_upsell",
    };

    private static final ThreadLocal<Object> READING_LIVE = new ThreadLocal<Object>();

    private final Map<String, Boolean> forced;
    private final Map<String, Boolean> chosen;
    private final ConcurrentHashMap<String, Boolean> defaults = new ConcurrentHashMap<String, Boolean>();

    Flags(Map<String, Boolean> forced, Map<String, Boolean> chosen) {
        this.forced = forced;
        this.chosen = chosen;
    }

    public static void install(SharedPreferences prefs, boolean ads, boolean upsells) {
        install(prefs.getAll(), ads, upsells);
    }

    public static void install(Map<String, ?> stored, boolean ads, boolean upsells) {
        Map<String, Boolean> forced = new HashMap<String, Boolean>();
        if (ads) for (String key : AD_FLAGS) forced.put(key, Boolean.FALSE);
        if (upsells) for (String key : UPSELL_FLAGS) forced.put(key, Boolean.FALSE);
        gate = new Flags(forced, chosen(stored));
    }

    /** What the user forced on the flags page, as stored now. */
    public static Map<String, Boolean> chosen(SharedPreferences prefs) {
        return chosen(prefs.getAll());
    }

    static Map<String, Boolean> chosen(Map<String, ?> stored) {
        Map<String, Boolean> chosen = new HashMap<String, Boolean>();
        for (Map.Entry<String, ?> e : stored.entrySet()) {
            if (e.getKey().startsWith(PREFIX) && e.getValue() instanceof Boolean) {
                chosen.put(e.getKey().substring(PREFIX.length()), (Boolean) e.getValue());
            }
        }
        return chosen;
    }

    /** Null, or the value Ad Block or Hide upsells forces the flag to (its row is locked then). */
    public static Boolean forcedBySwitches(String key, boolean ads, boolean upsells) {
        if (ads && contains(AD_FLAGS, key)) return Boolean.FALSE;
        if (upsells && contains(UPSELL_FLAGS, key)) return Boolean.FALSE;
        return null;
    }

    static boolean contains(String[] keys, String key) {
        for (String k : keys) if (k.equals(key)) return true;
        return false;
    }

    /** Called by the patched parser for every boolean it is asked for. */
    @Override
    public Object put(Object key, Object inCodeDefault) {
        if (!(key instanceof String) || READING_LIVE.get() != null) return null;
        String k = (String) key;
        if (inCodeDefault instanceof Boolean && !defaults.containsKey(k)) defaults.put(k, (Boolean) inCodeDefault);
        Boolean value = forced.get(k);
        return value != null ? value : chosen.get(k);
    }

    @Override
    public Object get(Object key) {
        return null;
    }

    @Override
    public Set entrySet() {
        return Collections.emptySet();
    }

    /** Every boolean Spotify asked for since it started, sorted. */
    public static List<String> seen() {
        List<String> keys = new ArrayList<String>();
        if (gate instanceof Flags) keys.addAll(((Flags) gate).defaults.keySet());
        Collections.sort(keys);
        return keys;
    }

    /** The default written in Spotify's code, or null if Spotify hasn't asked for the flag. */
    public static Boolean inCodeDefault(String key) {
        return gate instanceof Flags ? ((Flags) gate).defaults.get(key) : null;
    }

    /**
     * What Spotify's configuration says for the flag, without the mod's forcing: TRUE or FALSE when its
     * servers set it, null when they don't (then the in-code default applies) or it can't be read.
     */
    public static Boolean live(String key) {
        Object p = parser;
        if (p == null) return null;
        Method read = booleanReader(p.getClass());
        if (read == null) return null;
        READING_LIVE.set(Boolean.TRUE);
        try {
            boolean whenTrue = (Boolean) read.invoke(p, key, Boolean.TRUE);
            boolean whenFalse = (Boolean) read.invoke(p, key, Boolean.FALSE);
            return whenTrue == whenFalse ? Boolean.valueOf(whenTrue) : null;
        } catch (Throwable t) {
            return null;
        } finally {
            READING_LIVE.remove();
        }
    }

    static Method booleanReader(Class<?> type) {
        for (Method m : type.getDeclaredMethods()) {
            Class<?>[] params = m.getParameterTypes();
            if (m.getReturnType() == boolean.class && params.length == 2 && params[0] == String.class
                    && params[1] == boolean.class) {
                m.setAccessible(true);
                return m;
            }
        }
        return null;
    }
}
