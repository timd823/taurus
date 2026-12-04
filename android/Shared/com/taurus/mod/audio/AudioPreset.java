package com.taurus.mod.audio;

// One preset: the iOS AudioEffectsPresets.m built-ins, reduced to what Android's system effects can do
// (15-band EQ, bass boost, stereo widening, preset reverb, headroom, and from Android 9 a compressor and
// a limiter through DynamicsProcessing). No tube or crossfeed.
public final class AudioPreset {
    public final String name;
    public final String detail;
    public final double[] eq15;
    public final double bassDb;
    public final double postGainDb;
    public final int widenPercent;
    public final int reverb;
    /** The quiet parts lifted, the loud ones held (Late night): DynamicsProcessing's compressor, Android 9+. */
    public final boolean compress;

    AudioPreset(String name, String detail, double[] eq15, double bassDb, double postGainDb, int widenPercent, int reverb) {
        this(name, detail, eq15, bassDb, postGainDb, widenPercent, reverb, false);
    }

    AudioPreset(String name, String detail, double[] eq15, double bassDb, double postGainDb, int widenPercent, int reverb,
                boolean compress) {
        this.name = name;
        this.detail = detail;
        this.eq15 = eq15;
        this.bassDb = bassDb;
        this.postGainDb = postGainDb;
        this.widenPercent = widenPercent;
        this.reverb = reverb;
        this.compress = compress;
    }

    // android.media.audiofx.PresetReverb presets
    public static final int NO_REVERB = -1;
    static final int LARGE_HALL = 5;

    private static final double[] FLAT = new double[15];

    public static final AudioPreset[] BUILT_IN = new AudioPreset[] {
        new AudioPreset("Bass boost", "Bass boost at 8 dB", FLAT, 8, 0, 0, NO_REVERB),
        new AudioPreset("Vocal clarity", "Equalizer on voices",
            new double[] {-2, -1, 0, 0, 0, 1, 2, 3, 3, 2, 1, 0, -1, -1, -2}, 0, 0, 0, NO_REVERB),
        new AudioPreset("Late night", "Less bass, a little lift on the quiet parts' level",
            new double[] {-6, -5, -4, -2, -1, 0, 0, 0, 0, 0, 0, 0, -1, -2, -2}, 0, 3, 0, NO_REVERB, true),
        new AudioPreset("Concert hall", "A large hall's reverb, a wider stage", FLAT, 0, 0, 65, LARGE_HALL),
        new AudioPreset("Warm analog", "A warm equalizer",
            new double[] {2, 2, 2, 1, 1, 0, 0, 0, 0, -1, -1, -2, -2, -3, -3}, 0, 0, 0, NO_REVERB),
        new AudioPreset("Headphone comfort", "A softer top",
            new double[] {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, -2, -2, -3, -3}, 0, 0, 0, NO_REVERB),
        new AudioPreset("Wide stereo", "Stereo widening", FLAT, 0, 0, 75, NO_REVERB),
        new AudioPreset("Hardtekk punch", "Kick at 63-160 Hz, with headroom",
            new double[] {0, 1, 3, 4, 3, 0, -2, -2, -1, 0, 1, 1, 0, 0, 0}, 4, -5, 0, NO_REVERB),
        new AudioPreset("Hardtekk Max", "Stronger sub bass and kick attack, with headroom",
            new double[] {0, 2, 5, 6, 5, 2, -2, -3, -2, 0, 2, 3, 2, 1, 0}, 6, -7, 0, NO_REVERB),
    };
}
