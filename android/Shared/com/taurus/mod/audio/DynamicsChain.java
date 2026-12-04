package com.taurus.mod.audio;

import android.annotation.TargetApi;
import android.media.audiofx.DynamicsProcessing;

/**
 * The fuller chain on Android 9 and up, closer to iOS's own engine than the system equalizer:
 * Android's DynamicsProcessing on Spotify's session with
 *   input gain   the preset's headroom (post gain),
 *   pre EQ       15 bands at the iOS centres (25 Hz to 16 kHz), the bass boost folded in as a shelf,
 *   compressor   for Late night only: the quiet parts lifted, the loud ones held,
 *   limiter      always, so a boosted preset never clips.
 * Kept apart from Effects so a phone below Android 9 never loads these classes.
 */
@TargetApi(28)
final class DynamicsChain {
    private DynamicsChain() {}

    /** The edge between two bands: the geometric middle of their centres. */
    static float[] cutoffs() {
        double[] c = EqMapper.CENTERS_HZ;
        float[] out = new float[c.length];
        for (int i = 0; i < c.length; i++) out[i] = i + 1 < c.length ? (float) Math.sqrt(c[i] * c[i + 1]) : 20000f;
        return out;
    }

    /** Each band's gain in dB: the preset's EQ with the bass boost as a shelf below about 120 Hz. */
    static float[] gains(AudioPreset p) {
        double[] c = EqMapper.CENTERS_HZ;
        float[] out = new float[c.length];
        for (int i = 0; i < c.length; i++) {
            double shelf = c[i] <= 63 ? 1 : c[i] <= 100 ? 0.6 : c[i] <= 160 ? 0.25 : 0;
            out[i] = (float) (p.eq15[i] + p.bassDb * shelf);
        }
        return out;
    }

    static DynamicsProcessing attach(int session, AudioPreset p, boolean compress) {
        float[] cut = cutoffs();
        float[] gain = gains(p);
        DynamicsProcessing.Config cfg = new DynamicsProcessing.Config.Builder(
                DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION, 2,
                true, cut.length,      // pre EQ
                compress, 1,           // multiband compressor, one band
                false, 0,              // post EQ
                true)                  // limiter
                .build();
        DynamicsProcessing dp = new DynamicsProcessing(0, session, cfg);
        DynamicsProcessing.Eq eq = new DynamicsProcessing.Eq(true, true, cut.length);
        for (int i = 0; i < cut.length; i++) {
            DynamicsProcessing.EqBand band = eq.getBand(i);
            band.setEnabled(true);
            band.setCutoffFrequency(cut[i]);
            band.setGain(gain[i]);
        }
        dp.setPreEqAllChannelsTo(eq);
        if (compress) {
            DynamicsProcessing.Mbc mbc = new DynamicsProcessing.Mbc(true, true, 1);
            DynamicsProcessing.MbcBand b = mbc.getBand(0);
            b.setEnabled(true);
            b.setCutoffFrequency(20000f);
            b.setAttackTime(10f);
            b.setReleaseTime(200f);
            b.setRatio(3f);
            b.setThreshold(-30f);
            b.setKneeWidth(10f);
            b.setNoiseGateThreshold(-90f);
            b.setExpanderRatio(1f);
            b.setPreGain(0f);
            b.setPostGain(6f);
            dp.setMbcAllChannelsTo(mbc);
        }
        dp.setLimiterAllChannelsTo(new DynamicsProcessing.Limiter(true, true, 0, 1f, 60f, 10f, -1f, 0f));
        dp.setInputGainAllChannelsTo((float) p.postGainDb);
        dp.setEnabled(true);
        return dp;
    }
}
