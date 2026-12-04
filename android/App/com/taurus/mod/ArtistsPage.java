package com.taurus.mod;

import android.app.Activity;
import android.graphics.Color;
import android.view.View;
import android.widget.LinearLayout;
import com.taurus.mod.artistblock.ArtistBlock;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.List;

/** Mod Settings > Blocked artists: block the artists of the song playing now, unblock any. */
final class ArtistsPage {
    private final Activity activity;
    private LinearLayout root;

    ArtistsPage(Activity activity) {
        this.activity = activity;
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private void rebuild() {
        root.removeAllViews();
        build();
    }

    private void build() {
        Activity a = activity;
        root.addView(Ui.title(a, "Blocked artists"));
        root.addView(Ui.note(a, "A song by a blocked artist is skipped as soon as it starts. Applies at once."));

        root.addView(Ui.section(a, "Playing now"));
        Track t = PlayerWatch.current();
        if (t == null || !t.isMusic()) {
            root.addView(Ui.note(a, "Nothing is playing. Start a song in Spotify, then come back here."));
        } else {
            root.addView(Ui.text(a, t.title, 17, Color.WHITE, 0, Ui.dp(a, 4)));
            for (int i = 0; i < t.artistUris.size(); i++) {
                String uri = t.artistUris.get(i);
                String name = t.artistNames.get(i);
                if (uri.isEmpty()) continue;
                boolean blocked = ArtistBlock.isBlocked(a, uri);
                root.addView(Ui.button(a, (blocked ? "Blocked: " : "Block ") + name,
                        blocked ? null : new Block(this, uri, name)));
            }
        }

        root.addView(Ui.section(a, "Blocked"));
        List<ArtistBlock.Artist> all = ArtistBlock.list(a);
        if (all.isEmpty()) root.addView(Ui.note(a, "No artist is blocked."));
        for (ArtistBlock.Artist artist : all) {
            root.addView(Ui.button(a, "Unblock " + artist.name, new Unblock(this, artist.uri)));
        }
    }

    private static final class Block implements View.OnClickListener {
        private final ArtistsPage page;
        private final String uri;
        private final String name;

        Block(ArtistsPage page, String uri, String name) {
            this.page = page;
            this.uri = uri;
            this.name = name;
        }

        @Override
        public void onClick(View v) {
            ArtistBlock.block(page.activity, uri, name);
            page.rebuild();
        }
    }

    private static final class Unblock implements View.OnClickListener {
        private final ArtistsPage page;
        private final String uri;

        Unblock(ArtistsPage page, String uri) {
            this.page = page;
            this.uri = uri;
        }

        @Override
        public void onClick(View v) {
            ArtistBlock.unblock(page.activity, uri);
            page.rebuild();
        }
    }
}
