# Taurus Android Status

A tiny standalone iOS app (not a Spotify tweak) that shows progress on the Android port of Taurus.
It is not signed with a certificate — install it with AltStore, Sideloadly, Feather, esign or
similar, which sign it themselves on install.

## How it stays current

- `Resources/status.json` holds the current milestones and overall percentage. It gets edited as
  work on the Android app happens.
- The app bundles that file, but also pulls the live copy from this branch on launch and on
  pull-to-refresh, so it can show new progress without a reinstall.
- `.github/workflows/build-android-status-app.yml` rebuilds the app and republishes it to the
  `taurus-android-status-latest` GitHub release every time `status-app/` changes on this branch, so
  there is always a fresh unsigned `.ipa` to download and sideload.

## Build locally (needs a Mac with Xcode + Theos)

```
THEOS=/path/to/theos gmake -C status-app clean all
```

The built `TaurusAndroidStatus.app` lands under `status-app/.theos/obj`; zip it into
`Payload/TaurusAndroidStatus.app` to get an installable `.ipa`, same as the CI workflow does.
