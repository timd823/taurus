package com.taurus.mod.haptics;

/**
 * Kicks and bass hits out of an FFT frame, plain Java so the JVM tests run it: the low band's energy
 * against its own running average, a hit when it jumps well above it, and no two hits closer than a
 * refractory gap. Answers the strength of a hit, 0 to 1, or 0.
 */
public final class BeatDetector {
    private static final double LOW_HZ = 40;
    private static final double HIGH_HZ = 150;
    private static final double JUMP = 1.45;
    private static final double FLOOR = 1e-4;
    private static final long GAP_MS = 110;

    private double average;
    private long lastHit = -GAP_MS;

    /**
     * @param fft Visualizer's FFT bytes: [0] DC, [1] Nyquist, then real/imaginary pairs per bin
     * @param samplingRateHz the capture's sampling rate
     */
    public double hit(byte[] fft, double samplingRateHz, long nowMs) {
        int n = fft.length;
        if (n < 4 || samplingRateHz <= 0) return 0;
        double binHz = samplingRateHz / n;
        int from = Math.max(1, (int) Math.ceil(LOW_HZ / binHz));
        int to = Math.min(n / 2 - 1, Math.max(from, (int) Math.floor(HIGH_HZ / binHz)));
        double e = 0;
        for (int k = from; k <= to; k++) {
            double re = fft[2 * k] / 128.0;
            double im = fft[2 * k + 1] / 128.0;
            e += re * re + im * im;
        }
        e /= (to - from + 1);
        double before = average;
        average = average == 0 ? e : average * 0.9 + e * 0.1;
        if (e < FLOOR || before == 0 || e < before * JUMP || nowMs - lastHit < GAP_MS) return 0;
        lastHit = nowMs;
        return Math.min(1, (e / before - JUMP) / 2 + 0.35);
    }
}
