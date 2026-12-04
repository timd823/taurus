package com.taurus.mod.adblock;

import java.lang.annotation.Annotation;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.lang.reflect.ParameterizedType;
import java.lang.reflect.Type;
import java.lang.reflect.WildcardType;
import java.util.AbstractMap;
import java.util.Collections;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Hide upsells: Spotify's Premium prompts, in-app messages and upsell offers, answered empty.
 *
 * Those come over Retrofit, whose proxy InvocationHandler patch_upsell.py hooks: before Retrofit builds
 * a request it asks {@link #gate} (a Map, because Map.get is a method Spotify's full classes2 already
 * references) for the interface method being called. A non-null answer is returned instead of making
 * the call. This decides from the method's path annotation (obfuscated, but its toString carries the
 * path) and answers with the response message's empty default, the way the iOS side answers a blocked
 * request with what its reader parses for: no message, no offer, "no upsell", and nothing to retry.
 * Calls whose answer can't be built that way pass untouched.
 */
public final class RetrofitGate extends AbstractMap {
    /** Read by the patched handler; null lets every call through. */
    public static Map gate;

    static final String[] UPSELL_PATHS = {
        // The client messaging platform: Premium modals, banners and sheets shown over the app.
        "pendragon/com.spotify.pendragon.v1.ClientMessageService/FetchMessage",
        // Whether to show an upsell where a free user taps, and which one.
        "upsell/v1/should-upsell",
        "upsell/v1/batch-should-upsell",
        "upsell/v1/contextual-upsell",
        "sellout/v2/upsell/",
        "premium-marketing/spotify.premiummarketing.v1.PremiumMarketingUpsellService/",
    };

    private static final Object PASS = new Object();
    private final ConcurrentHashMap<Method, Object> replies = new ConcurrentHashMap<Method, Object>();

    public static void install(boolean hideUpsells) {
        gate = hideUpsells ? new RetrofitGate() : null;
    }

    @Override
    public Object get(Object key) {
        if (!(key instanceof Method)) return null;
        Method method = (Method) key;
        Object reply = replies.get(method);
        if (reply == null) {
            reply = decide(method);
            replies.put(method, reply == null ? PASS : reply);
        }
        if (reply == PASS) return null;
        Counters.upsells++;
        return reply;
    }

    @Override
    public Set entrySet() {
        return Collections.emptySet();
    }

    static Object decide(Method method) {
        try {
            if (!matches(pathOf(method))) return null;
            Type[] params = method.getGenericParameterTypes();
            Class<?> returned = method.getReturnType();
            if (returned == Object.class && params.length > 0) {
                // A suspend fun: its last parameter is Continuation<? super Response>, and it may return
                // its result at once instead of suspending.
                return emptyMessage(typeArgument(params[params.length - 1]));
            }
            Object empty = emptyMessage(typeArgument(method.getGenericReturnType()));
            if (empty == null) return null;
            // Single<Response> and the other Rx types: just(response), looked up by name since RxJava
            // keeps its public names in this build; a type without one passes.
            Method just = returned.getMethod("just", Object.class);
            if (!returned.isAssignableFrom(just.getReturnType())) return null;
            return just.invoke(null, empty);
        } catch (Throwable t) {
            return null;
        }
    }

    static String pathOf(Method method) {
        StringBuilder all = new StringBuilder();
        for (Annotation annotation : method.getAnnotations()) all.append(annotation).append('\n');
        return all.toString();
    }

    static boolean matches(String annotations) {
        for (String path : UPSELL_PATHS) {
            if (annotations.contains(path)) return true;
        }
        return false;
    }

    static Type typeArgument(Type type) {
        if (!(type instanceof ParameterizedType)) return null;
        Type[] args = ((ParameterizedType) type).getActualTypeArguments();
        if (args.length != 1) return null;
        Type arg = args[0];
        if (arg instanceof WildcardType) {
            Type[] lower = ((WildcardType) arg).getLowerBounds();
            arg = lower.length == 1 ? lower[0] : null;
        }
        return arg;
    }

    /** A protobuf-lite message's empty default: every generated message class keeps DEFAULT_INSTANCE. */
    static Object emptyMessage(Type type) {
        if (!(type instanceof Class)) return null;
        try {
            Field field = ((Class<?>) type).getDeclaredField("DEFAULT_INSTANCE");
            field.setAccessible(true);
            return field.get(null);
        } catch (Throwable t) {
            return null;
        }
    }
}
