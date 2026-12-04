import com.taurus.mod.adblock.Counters;
import com.taurus.mod.adblock.RetrofitGate;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.reflect.Method;
import java.util.Map;

public final class UpsellGateTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    @Retention(RetentionPolicy.RUNTIME)
    @interface Post {
        String value();
    }

    /** Like a protobuf-lite message: a private static DEFAULT_INSTANCE. */
    static final class Response {
        private static final Response DEFAULT_INSTANCE = new Response();
    }

    static final class Plain {}

    interface Continuation<T> {}

    /** Like an Rx Single: a static just(Object). */
    public static class Rx<T> {
        final Object value;

        Rx(Object value) {
            this.value = value;
        }

        public static Rx just(Object value) {
            return new Rx(value);
        }
    }

    interface Api {
        @Post("pendragon/com.spotify.pendragon.v1.ClientMessageService/FetchMessageList")
        Rx<Response> messages(Object request);

        @Post("upsell/v1/should-upsell")
        Object shouldUpsell(Object request, Continuation<? super Response> continuation);

        @Post("upsell/v1/should-upsell")
        Object shouldUpsellPlain(Object request, Continuation<? super Plain> continuation);

        @Post("playlist/v2/playlist")
        Rx<Response> playlist(Object request);
    }

    static Method method(String name) throws Exception {
        for (Method m : Api.class.getDeclaredMethods()) if (m.getName().equals(name)) return m;
        throw new NoSuchMethodException(name);
    }

    public static void main(String[] a) throws Exception {
        RetrofitGate.install(true);
        Map gate = RetrofitGate.gate;
        Object messages = gate.get(method("messages"));
        check(messages instanceof Rx && ((Rx) messages).value == Response.DEFAULT_INSTANCE,
                "Rx upsell call answered with just(empty response)");
        check(gate.get(method("shouldUpsell")) == Response.DEFAULT_INSTANCE, "suspend upsell call answered empty at once");
        check(gate.get(method("shouldUpsellPlain")) == null, "no empty default: passes");
        check(gate.get(method("playlist")) == null, "other paths pass");
        check(gate.get("not a method") == null, "non-method key passes");
        int before = Counters.upsells;
        gate.get(method("messages"));
        gate.get(method("playlist"));
        check(Counters.upsells == before + 1, "only blocked calls are counted");
        RetrofitGate.install(false);
        check(RetrofitGate.gate == null, "off: no gate");
        if (fails > 0) throw new AssertionError(fails + " failed");
    }
}
