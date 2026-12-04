package com.taurus.mod.audio;

// Maps the iOS 15-band curve onto however many bands the device's Equalizer has, by interpolating
// in log-frequency, then lifting/lowering by the post gain and clamping to the device's range.
public final class EqMapper {
    private EqMapper() {}

    public static final double[] CENTERS_HZ = {
        25, 40, 63, 100, 160, 250, 400, 630, 1000, 1600, 2500, 4000, 6300, 10000, 16000
    };

    public static double gainAt(double[] gainsDb, double hz) {
        if (hz <= CENTERS_HZ[0]) return gainsDb[0];
        int last = CENTERS_HZ.length - 1;
        if (hz >= CENTERS_HZ[last]) return gainsDb[last];
        for (int i = 0; i < last; i++) {
            if (hz <= CENTERS_HZ[i + 1]) {
                double a = Math.log(CENTERS_HZ[i]);
                double b = Math.log(CENTERS_HZ[i + 1]);
                double t = (Math.log(hz) - a) / (b - a);
                return gainsDb[i] + (gainsDb[i + 1] - gainsDb[i]) * t;
            }
        }
        return gainsDb[last];
    }

    // centerMilliHz: Equalizer.getCenterFreq(band) per band; levels in millibels.
    public static short[] bandLevels(double[] gainsDb, double postGainDb, int[] centerMilliHz, int minMb, int maxMb) {
        short[] out = new short[centerMilliHz.length];
        for (int i = 0; i < out.length; i++) {
            double mb = (gainAt(gainsDb, centerMilliHz[i] / 1000.0) + postGainDb) * 100.0;
            if (mb < minMb) mb = minMb;
            if (mb > maxMb) mb = maxMb;
            out[i] = (short) Math.round(mb);
        }
        return out;
    }
}
