package io.reactivex.rxjava3.core;

import io.reactivex.rxjava3.functions.Function;

// Compile-time stub only (never packaged): erasure matches the real RxJava 3 Single that ships
// inside Spotify, so calls resolve against the real class at runtime.
public class Single {
    public static Single just(Object item) { return null; }
    public static Single error(Throwable t) { return null; }
    public final Single onErrorResumeNext(Function fn) { return null; }
    public final Single map(Function fn) { return null; }
}
