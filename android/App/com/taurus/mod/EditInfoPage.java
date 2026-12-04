package com.taurus.mod;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.view.View;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.Toast;
import com.taurus.mod.edits.TrackEdits;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Map;

/**
 * Mod Settings > Edit info: the song playing now under another title, artist, album or cover. Android's
 * now playing (lock screen, notification, Bluetooth, car) shows the edit; Spotify's own screens don't.
 */
final class EditInfoPage {
    static final int REQUEST_COVER = 66;

    private final Activity activity;
    private final SharedPreferences prefs;
    private LinearLayout root;
    private Track track;
    private EditText title;
    private EditText artist;
    private EditText album;
    private String cover;

    EditInfoPage(Activity activity) {
        this.activity = activity;
        this.prefs = activity.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private void build() {
        Activity a = activity;
        root.addView(Ui.title(a, "Edit info"));
        root.addView(Ui.note(a, "The song playing now under the names and cover you choose, on the lock screen, the "
                + "notification, Bluetooth and car displays. Neither the song nor Spotify's own screens change."));
        track = PlayerWatch.current();
        if (track == null || !track.isMusic()) {
            root.addView(Ui.note(a, "Nothing is playing. Start a song in Spotify, then come back here."));
            return;
        }
        Map<String, String> edit = TrackEdits.editFor(prefs, track.uri);
        cover = edit.get(TrackEdits.COVER);
        title = field("Title", edit.containsKey(TrackEdits.TITLE) ? edit.get(TrackEdits.TITLE) : track.title);
        artist = field("Artist", edit.containsKey(TrackEdits.ARTIST) ? edit.get(TrackEdits.ARTIST) : track.artist());
        album = field("Album", edit.containsKey(TrackEdits.ALBUM) ? edit.get(TrackEdits.ALBUM) : track.album);
        root.addView(Ui.text(a, cover == null ? "Cover: the song's own" : "Cover: your picture", 15, Color.WHITE,
                Ui.dp(a, 12), 0));
        root.addView(Ui.button(a, "Choose a cover", new PickCover(a)));
        if (cover != null) root.addView(Ui.button(a, "Use the song's own cover", new DropCover(this)));
        root.addView(Ui.button(a, "Save", new Save(this)));
        if (!edit.isEmpty()) root.addView(Ui.button(a, "Put the song's own info back", new Restore(this)));
    }

    private EditText field(String label, String value) {
        Activity a = activity;
        root.addView(Ui.text(a, label, 13, Color.GRAY, Ui.dp(a, 10), 0));
        EditText e = new EditText(a);
        e.setTextColor(Color.WHITE);
        e.setSingleLine(true);
        e.setText(value == null ? "" : value);
        root.addView(e);
        return e;
    }

    private void rebuild() {
        root.removeAllViews();
        build();
    }

    void onCoverPicked(Intent data) {
        if (track == null || data.getData() == null) return;
        try {
            InputStream in = activity.getContentResolver().openInputStream(data.getData());
            try {
                cover = TrackEdits.storeCover(activity, track.uri, in);
            } finally {
                if (in != null) in.close();
            }
            save();
        } catch (Exception e) {
            Toast.makeText(activity, "Could not use that picture: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    void save() {
        if (track == null) return;
        Map<String, String> edit = new HashMap<String, String>();
        if (title != null) edit.put(TrackEdits.TITLE, title.getText().toString());
        if (artist != null) edit.put(TrackEdits.ARTIST, artist.getText().toString());
        if (album != null) edit.put(TrackEdits.ALBUM, album.getText().toString());
        if (cover != null) edit.put(TrackEdits.COVER, cover);
        TrackEdits.save(prefs, track, edit);
        TrackEdits.repush();
        Toast.makeText(activity, "Saved.", Toast.LENGTH_SHORT).show();
    }

    private static final class PickCover implements View.OnClickListener {
        private final Activity activity;

        PickCover(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            pick.addCategory(Intent.CATEGORY_OPENABLE);
            pick.setType("image/*");
            try {
                activity.startActivityForResult(pick, REQUEST_COVER);
            } catch (Exception e) {
                Toast.makeText(activity, "No file picker on this phone.", Toast.LENGTH_LONG).show();
            }
        }
    }

    private static final class DropCover implements View.OnClickListener {
        private final EditInfoPage page;

        DropCover(EditInfoPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            page.cover = null;
            page.save();
            page.rebuild();
        }
    }

    private static final class Save implements View.OnClickListener {
        private final EditInfoPage page;

        Save(EditInfoPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            page.save();
            page.rebuild();
        }
    }

    private static final class Restore implements View.OnClickListener {
        private final EditInfoPage page;

        Restore(EditInfoPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            page.prefs.edit().remove(TrackEdits.PREFIX + page.track.uri).apply();
            page.cover = null;
            TrackEdits.restore();
            page.rebuild();
        }
    }
}
