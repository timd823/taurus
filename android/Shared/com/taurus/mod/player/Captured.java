package com.taurus.mod.player;

import android.media.session.MediaSession;

/**
 * What the smali patches hand over from Spotify's code. They write these fields with sput-object,
 * which adds no method reference to a dex whose method table is already full (classes2 is).
 *
 * playerState: every com.spotify.player.model.AutoValue_PlayerState as it is built (its constructor).
 * session:     the framework MediaSession Spotify publishes its now playing metadata on.
 */
public final class Captured {
    public static volatile Object playerState;
    public static volatile MediaSession session;

    private Captured() {}
}
