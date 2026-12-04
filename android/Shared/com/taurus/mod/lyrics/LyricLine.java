package com.taurus.mod.lyrics;

public final class LyricLine {
    public final long startMs;
    public final String text;

    public LyricLine(long startMs, String text) {
        this.startMs = startMs;
        this.text = text;
    }
}
