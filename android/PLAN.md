# Taurus for Android — plan

Status: **planning only**, nothing built yet. Mirrors the iOS tweak's approach and layering
(`AGENTS.md`), translated to Android's tooling. Tracked for the owner in the status-app
(`status-app/`), which pulls its milestone list from this plan.

## Injection method — decided

**Patch the APK directly, no root.** Same spirit as the iOS side: there, a decrypted IPA gets a
dylib injected into it and is sideloaded unsigned; here, a stock Spotify APK gets our code injected
as extra classes and is rebuilt, re-signed with a throwaway key, and sideloaded as a normal APK.
No Xposed/LSPosed, no root required on the phone.

Pipeline (one-time per Spotify version, same shape as `scripts/pipeline.sh`):

1. `apktool d spotify.apk` — unpack to smali + resources.
2. Our mod code is written in Kotlin/Java, compiled separately to its own `classes*.dex` (or to
   smali directly for tiny hooks), and merged into the decompiled tree.
3. A handful of smali edits at known entry points (first `Application.onCreate` Spotify runs, or
   the earliest activity/fragment per feature) call into our mod's init, the same role
   `%ctor`/`MSHookMessageEx` play in the Logos tweak.
4. `apktool b` to rebuild, `zipalign`, `apksigner sign` with a generated debug keystore (the Android
   equivalent of the unsigned-IPA + resign-on-sideload step).
5. Output: a single installable `.apk`, no Play Store, no root.

This can run **inside this Linux container** — unlike the iOS side, Android's SDK build tools
(`apktool`, `aapt2`, `apksigner`, `zipalign`, `d8`) are plain JVM/Linux tools, not macOS-only. Once
real code exists this plan can move a lot faster than the iOS side, which always needs a macOS CI
runner.

## Scope for v1 — decided

Native-equivalent only: tweak Spotify's own Android screens and behaviour. No Material/"Redesigned"
rewrite yet. If that happens later it gets its own layer and its own look, exactly like
`Redesigned/` stayed separate from `Native/` on iOS — not decided now.

## Layers (`android/`, mirrors `tweak/Sources/`)

| Layer | What | Notes |
|---|---|---|
| `Core/` | infrastructure: logging, prefs storage, the hook/patch registry | no Android equivalent of Logos — hooks are smali edits at build time, not a runtime hook framework, so "Core" here is mostly shared utilities and the prefs store |
| `Shared/` | behaviour that doesn't touch Spotify's UI: ad block, privacy, lyrics sources, audio effects | closest 1:1 port target — least UI-coupled, so first real feature candidates |
| `Native/` | Spotify's own Activities/Fragments/Views, patched | needs the APK to map Spotify's Android view hierarchy (equivalent of `trees/clean/` from `make session`) before any hook is written |
| `Redesigned/` | the glass look (Android's stand-in for Liquid Glass) | only runs when "Redesigned UI" was on at launch and the device has Android 12; never imported by `Native/` |
| `App/` | the mod's own settings screen | a plain Activity added wholesale, not a patch — simplest to scaffold once a hook exists to launch it from somewhere in Spotify's UI |

## Target versions — decided

- **Spotify base:** Android `9.2.2.2593` — matches the iOS side's pinned Spotify `9.2.2`, so
  feature parity between both platforms' mods stays meaningful version-for-version.
- **Feature baseline to port:** iOS Taurus `1.0.5` (the latest working release, see
  [taurus-1.0.5-spotify-9.2.2](https://github.com/timd823/taurus/releases/tag/taurus-1.0.5-spotify-9.2.2))
  — that release's feature set (Hardtekk/Hardtekk Max presets, DJ lyrics, Headphones/AutoEq
  shortcut, Performance profiles, etc., see `CHANGELOG.md`) is what "done" means for each
  `Shared/`/`Native/` milestone below, not a moving target of whatever iOS has at the time.

## First real milestones, in order

1. **Get a base APK.** Spotify Android `9.2.2.2593`, ideally a single universal APK (arm64-v8a),
   not a split bundle, so there's one file to decompile. (The owner will send this.)
2. **Decompile and map it.** `apktool d` + `jadx` (readable Java for reading, not for editing) to
   find: the Application class, the DI/analytics init Spotify runs first, and the equivalent of
   the ad-serving and lyrics-fetching code paths. This step produces notes, not code — the Android
   equivalent of this repo's `trees/clean/` and `docs/tweaks.md` reconnaissance.
3. **Prove the pipeline on a no-op.** Inject one trivial hook (e.g. a Toast on launch) through the
   full decompile → patch → rebuild → sign → install cycle, before touching any real feature. This
   is the Android equivalent of "verify release IPAs contain exactly one Taurus load command" in
   `build-spotify-9.2.2.yml` — proving the mechanism before building on top of it.
4. **First real feature: ad block or privacy.** Smallest surface area, no UI, mirrors how these
   already work as pure `Shared/` behaviour on iOS.
5. Everything else in `Shared/` (lyrics, audio effects, ...), then `Native/` screen tweaks, in
   whatever order the Spotify Android app's structure makes easiest once mapped.

## Toolchain — verified working in this container

`apktool` (2.9.3), `aapt2`, `apksigner`, `zipalign` and `d8` (Android build-tools r34) are confirmed
to run here on Linux, no macOS needed for this side. Note: `dl.google.com` wasn't on this
environment's network allowlist and had to be added (see the "Default" environment's network
settings) before the build-tools download worked — a one-time environment change, already done.

They're not committed (`android/.tools/` is gitignored, same as `*.apk`) since they're large
downloaded binaries, not project source; the exact download commands are simple enough to redo
and will move into `android/scripts/` once there's a real pipeline script to put them in.

## The real APK — decompiled, mapped, pipeline proven

Got the actual Spotify `9.2.2.2593` APK (`com.spotify.music`, versionCode `148653799`, confirmed via
`aapt dump badging`). apktool decompiled it: 18 `classes*.dex` files, arm64-v8a/armeabi-v7a/x86/
x86_64 native libs, heavily R8-obfuscated (package `p.*`, single/double-letter class and method
names throughout).

**The stable hook point is the manifest-registered `Application` class**, not anything inside it.
`AndroidManifest.xml` names `com.spotify.music.SpotifyApplication` as `android:name` on
`<application>` — components referenced from the manifest keep their real name even under R8's
default settings, because the manifest merger has to find them by that name at runtime. Everything
*inside* that class and its superclasses is fair game for renaming on every release (confirmed:
`SpotifyApplication extends p.hae1 extends p.q0q extends android.app.Application`, three
differently-obfuscated names already, likely different again next version). So the plan is:
walk up from the manifest's `Application` class, find the first superclass whose `onCreate()V`
contains `invoke-super {p0}, L...;->onCreate()V` (the real override, however it's named that
version) and patch our call in right after that — a **structural** fingerprint, not a name-based
one, closer to how the iOS side proves hooks against recorded view trees than to a fragile
hardcoded class/method name.

**No-op hook proven end-to-end.** Added a trivial `com/taurus/mod/Boot.smali`
(`Boot.init(Context)` → one `Log.i`), inserted one `invoke-static {p0}, Lcom/taurus/mod/Boot;
->init(Landroid/content/Context;)V` right after that real `onCreate`'s `invoke-super` call, then
ran the full cycle: `apktool b` → `zipalign -p 4` → `apksigner sign` (debug keystore) →
`apksigner verify`. Produced a validly signed, v2/v3-scheme-verified APK. Not yet installed on a
physical device (none attached to this session) — that's the one step of this milestone still
open, otherwise done.

One apktool quirk hit and worked around: adding the new class to the dex folder that already
contained an unrelated giant generated enum (`Lp/zs40;`) made apktool's dex writer fail with
`Unsigned short value out of range: 65536` while rebuilding that dex. Fix: put new classes in the
*same* `smali_classesN` folder as whatever existing class is already being patched (here:
alongside the patched `onCreate` class, in `smali_classes3`), not a dex apktool would otherwise
leave untouched and byte-copy as-is.

## First real feature: Ad Block — done, needs device verification

Spotify Android talks to most of its backend through **Esperanto**: typed RPC calls, one small
generated client class per call, each calling a shared, *unobfuscated* method —
`com.spotify.esperanto.esperanto.CoroutineClientBase.callSingle(serviceName, methodName, request,
continuation)`. The generated classes themselves (`Lp/n72;`, `Lp/dmc1;`, ...) get renamed every
release, but the shape doesn't: a suspend-fun-style method that loads a literal
`"spotify.ads.esperanto.proto.*"` service-name string and hands it to `callSingle`. That literal
string is as stable a fingerprint as the manifest trick above, just for finding ad calls instead
of the app's entry point.

`android/scripts/patch_ad_calls.py` finds every such method across the whole decompiled tree (19
of them this version — Ads, Capabilities, Slots, State, Events, Targeting, DeviceState, Settings,
Preview, AdOpportunity, all genuinely scoped to the ads module's own request/response types, not
shared app state) and patches each to `return-object` `null` immediately, before `callSingle` (and
so the real network call) ever runs. Downstream code already treats "no ad" as a normal outcome,
so a null response is a boring, safe no-op rather than a thrown error — same choice iOS's
`AdNetwork.x` makes ("A request for an ad is answered empty").

Ran the full cycle against it: fresh decompile → apply the no-op boot hook → `patch_ad_calls.py
--apply` → `apktool b` → `zipalign` → `apksigner sign` → `apksigner verify`. Valid, v2/v3-verified
signed APK. **Not yet installed on a physical device** (none attached to this session) — that's
the real test of whether blocking these 19 calls actually stops ads without breaking anything
else, still open.

One bug hit and fixed while building this: the first patch attempt inserted the short-circuit
`const/4` + `return-object` lines *before* each method's `.locals` directive. `.locals` has to be
the first statement in a method body (it declares the register window everything after it uses),
so that produced invalid smali. Fixed in `patch_ad_calls.py` to insert right after `.locals`
instead — worth remembering for any script that edits inside an existing method body, not just
appending a call after one (like the boot hook does).

## Privacy — done for Firebase/Crashlytics/Facebook, Branch still open

Much lower-risk than the ad-block patch: Firebase Analytics, Crashlytics and the Facebook SDK each
ship an **official, documented manifest meta-data opt-out** — no bytecode patching needed, no risk
of breaking an unrelated code path, just flipping flags the SDKs themselves already read:

- `firebase_crashlytics_collection_enabled` was `true` → set to `false`.
- `firebase_analytics_collection_deactivated` (absent, defaults to collecting) → added, `true`.
- `firebase_performance_collection_enabled` (absent) → added, `false`.
- `com.facebook.sdk.AdvertiserIDCollectionEnabled` (absent, defaults to collecting) → added,
  `false`. (`AutoInitEnabled` and `AutoLogAppEventsEnabled` were already `false` out of the box —
  Spotify ships Facebook Login/Share only, not Facebook analytics.)

Rebuilt, aligned, signed, verified, and confirmed with `aapt dump xmltree` on the *final signed
APK* that all four flags compiled through correctly.

**Branch (`io.branch.referral`) is dead code in this build, confirmed, not just assumed.** Checked:
no `io.branch.sdk.BranchKey` manifest meta-data (Branch cannot do anything without one), and only 3
tiny leftover classes remain (two UI dialog-row classes, one exception type) — no `Branch.smali`
entry class at all. Nothing to block because there's nothing running. Segment and the legacy
`com.google.android.gms.analytics` SDK aren't bundled either (checked the same way) — only a false
positive on an unrelated Spotify UI class named `changesegmentbutton`.

**Comscore is bundled and real** — `com.comscore.Analytics.start(Context)` is its one bootstrap
entry point (every other call — `notifyViewEvent`, `notifyUxActive`, etc. — is a no-op if the SDK
never started). Patched `start()` to `return-void` immediately, so Comscore stays permanently
dormant; nothing downstream calls into a half-started SDK since nothing ever starts it. Far lower
risk than patching scattered call sites.

**Google's resettable advertising ID is bundled too** (`com.google.android.gms.ads.identifier.
AdvertisingIdClient`, matches the `AD_ID` permission in the manifest) — used independently of
Comscore/Firebase for cross-app ad tracking. Patched `getAdvertisingIdInfo(Context)` to always
return `all-zeros ID + limitAdTrackingEnabled=true`: exactly what a real device looks like when the
user has "Limit Ad Tracking" on in Android settings, so every caller already has to handle this
outcome correctly — nothing new for Spotify's code to choke on.

Google Analytics' *modern* successor, bundled as part of `google_analytics_adid_collection` inside
Firebase Analytics itself, is already covered by the `firebase_analytics_collection_deactivated`
flag above. Doubleclick/Google Ads network requests go through Spotify's own ad RPC layer, already
blocked. Nothing else from iOS's `Privacy.x` list turned out to be present in this APK.

## Why the next features are a different shape of work

Ad Block and Privacy were both small, surgical edits to *existing* obfuscated methods — find a
stable fingerprint, make one method return early. The remaining `Shared/` features aren't that
shape:

- **Lyrics** (alternate sources for tracks Spotify has none for) needs real new application logic
  — an HTTP client, response parsing, a cache — not a one-method patch. That's new Java/Kotlin
  source compiled to its own dex and merged in, closer to how `Boot.smali` was added than how the
  ad calls were patched. (No Kotlin compiler in this container, only `javac` — new mod code needs
  to be plain Java, or a Kotlin toolchain needs adding first.) Spotify's own side is mapped enough
  to start: a Room-cached `lyrics_entities` table and known failure states (`LyricsNotFound`,
  `LyricsRetrievalFailed`) are the hook target, mirroring the iOS side's "offer lyrics Spotify
  itself has none for."
- **Audio effects** needs `vendor/audio` (libbs2b, wdl/eel2) cross-compiled for Android via the
  NDK and loaded through JNI — a different build system from anything done so far, unconfirmed
  whether it's a straightforward port or not.
- **Native screen tweaks** need Spotify's actual Android view hierarchy mapped — the equivalent of
  this repo's `trees/clean/` — which realistically needs a running device to inspect, not static
  decompilation.

All three are much harder to get right blind, with no device to install any of this on and see
what actually happens. Ad Block and Privacy were chosen first precisely because they were checkable
by static reasoning alone (does this literal string exist, does this method's contract allow
returning early); the next ones aren't.

## Mod Settings screen — done, needs device verification

A standalone, toggleable settings screen for the mod, launched from its own home-screen icon
(no need to find a hook point inside Spotify's own UI for v1 — that's still open, see "Open
questions" below). `android/App/com/taurus/mod/`:

- **`Mod.java`** — the mod's shared state: reads `SharedPreferences` once (`init(Context)`,
  called from the boot hook, same "switches read at launch, need a restart" convention
  `AGENTS.md` documents for the iOS side) and exposes `isAdBlockEnabled()` /
  `isPrivacyEnabled()`. Both smali patch scripts now call into these instead of always blocking —
  the mod is toggleable, not just a forced-on patch.
- **`SettingsActivity.java`** — a plain black-themed `Activity`, two switch rows (Ad Block,
  Privacy), writes straight to `SharedPreferences` on toggle. Registered in the manifest as its
  own launcher (`android:label="Taurus Mod"`, own entry on the home screen).

New compiled Java (not a smali edit) gets into the APK without ever touching apktool's smali
tree: `android/scripts/build_mod_dex.sh` compiles `android/App`'s sources with `javac` against a
downloaded `android.jar`, dexes with `d8 --min-api 24`, and zips the result into the already-built
APK as the next free `classesN.dex` — Android's native multidex (API 21+) loads any bundled
`classesN.dex` automatically, no manifest wiring needed for that part. One toolchain trap: this
container's `d8` crashes with an internal NPE on **anonymous inner classes** compiled by a modern
javac — `SettingsActivity`'s switch listener had to be a named static nested class
(`PrefToggleListener`) instead. Keep all new mod Java free of anonymous classes.

The manifest edits for this (the `SettingsActivity` entry, alongside the earlier privacy
meta-data flags) are now scripted too: `android/scripts/patch_manifest.py`, run on the fresh
decompile before `apktool b`.

Ran the full combined cycle for the first time — boot hook, 19 toggle-gated Ad Block patches, 2
toggle-gated Privacy patches, manifest privacy flags, `SettingsActivity` manifest entry,
`apktool b`, `build_mod_dex.sh` merge, `zipalign`, `apksigner sign`, `apksigner verify` — all in
one APK. Valid, v2/v3-verified signed APK produced. **Not yet installed on a physical device.**

Hit a second instance of the giant-enum apktool bug while combining everything: rebuilding
`smali_classes4` (which genuinely needs to change — the AdOpportunity ad-call patch,
`jv0.smali`, lives there) hit the same `Unsigned short value out of range: 65536` writing a
*different* dex's giant generated enum (`Lp/zh70;->values()`, this time), not `Lp/zs40;` from
before. Unlike the first occurrence, there's no file to move elsewhere here — `jv0.smali` has to
be edited, and it has to live in `smali_classes4`. Root cause: a dex file's type/method/string
pool is capped at 65536 entries total, and this one is sitting right at that ceiling already —
even the two or three *new* pool entries our toggle-gated template adds (a reference to
`Lcom/taurus/mod/Mod;` and its `isAdBlockEnabled()` method) are enough to tip it over, while the
plain unconditional template (just `const/4` + `return-object`, no new symbol at all) fits.
Fixed generically in `patch_ad_calls.py`: a `FRAGILE_SMALI_DIRS` set (currently
`smali_classes2`, `smali_classes4` — both proven to sit at this ceiling) makes any patch
landing in one of those folders fall back to the old unconditional template. The one practical
cost: the AdOpportunity call can't be toggled off independently from Settings — it's always
blocked, same as before toggles existed. The other 18 ad calls keep the toggle.

## Lyrics — client built and tested, Spotify hook NOT done

`android/Shared/com/taurus/mod/lyrics/`: `LrcLibClient` (blocking LRCLIB lookup by artist, title,
album, duration), `LrcParser` (LRC -> sorted `LyricLine`s, multi-stamp lines, skips `[ar:]`-style
tags), `MiniJson` (one-field extractor so there is no org.json dependency). Pure Java, so
`android/tests/LyricsTest.java` runs on a plain JVM here, including a live call: 104 synced lines
for a known track, empty list for an unknown one. `build_mod_dex.sh` now compiles `Shared/` too;
verified that d8 accepts it and the merged APK gains the classes.

**Hooked into Spotify** (see "Lyrics hook" below). Earlier mapping notes: `Lp/rhh0;` is the `LyricsNotFound` state object (a `Lp/thh0;` implementation, sibling
`Lp/shh0;`), produced by the state mapper `Lp/ngh0;` (and `Lp/jms1;`) when the backend response
is `Lp/bnh0;`. Replacing that state with a "lyrics loaded" state means building Spotify's
obfuscated line/timing model objects by hand and getting the view to render them; wrong guesses
here fail at runtime on a device, not at build time. Needs a device (or at least a logcat).

## Lyrics hook, audio effects, view-tree recorder — built, untested on a device

**Why patches use static fields, not methods.** R8 packed Spotify's dex files to the limit:
`classes.dex`/`classes2.dex` hold 65535, `classes4.dex`/`classes7.dex` exactly 65536 method
references (header counters, checked). A patch that adds even one new method reference to such a dex
makes apktool's dex writer fail with `Unsigned short value out of range: 65536` (the earlier
"giant enum" errors were this, not the enum). So patched code in Spotify's dex files reads the
toggles with `sget-boolean Mod.adBlock/privacy/lyrics` (fields have lots of room), the two audio
hooks share one method, and `make_room.py` moves the three biggest uninvolved classes from the full
`smali_classes7` to the nearly empty `smali_classes13` before the lyrics hook needs a method there.
This replaced the earlier fragile-folder fallback; every ad call is toggleable again.

**Lyrics hook** (`patch_lyrics.py`, structural): Spotify decides "has lyrics" in the one method that
takes a `ContextTrack`, returns boolean and reads the metadata key `has_lyrics` (`p.odh0.a`): it now
remembers the track (`LyricsHook.noteTrack`) and answers true so the request is always tried. The
request itself is the Retrofit method annotated `color-lyrics/v3/track/{trackId}`; its call site's
`Single` gets `.onErrorResumeNext`, and when Spotify has no lyrics (error) we ask LRCLIB, encode the
lines as a real `LyricsWrapperResponse` protobuf (`SpotifyLyricsEncoder`, field numbers from the
decompiled classes, sync type LINE_SYNCED) and let Spotify's own generated parser build the object,
so its normal lyrics UI renders them. Metadata keys read from `ContextTrack.metadata()`: `title`,
`artist_name`, `album_title`, `duration` (`artist_name` confirmed in the APK, the others by
convention — if a track never matches, check these first). RxJava is compiled against non-generic
stubs in `android/stubs` (never packaged).

**Audio effects** (`patch_audio.py`): Spotify's unobfuscated `AudioEffectsListener` already
announces its real AudioTrack session to system equalizers; `enableEqualizer(I)V` /
`disableEqualizer(I)V` now also call `Effects.onSession(id, open)`. `Effects` attaches Android's
`Equalizer`, `BassBoost`, `Virtualizer` and `PresetReverb` per session and applies one of nine
presets ported from iOS `AudioEffectsPresets.m` (the 15-band curves are interpolated onto the
device's bands by `EqMapper`, tested). Subset of the iOS DSP: no compander, tube, crossfeed,
limiter or convolver; `post gain` is applied as an offset on the EQ bands. No NDK was needed.

**View-tree recorder** (`Native/.../TreeRecorder`): the counterpart of `make session`. With
"Record view trees" on, every screen's hierarchy (class, resource id, bounds, visibility, text) is
written to `Android/data/com.spotify.music/files/trees/`, and the settings screen has a "Share
latest recorded tree" button. **Native tweaks themselves are not built**: without recorded trees
there is nothing to prove a hook against (AGENTS.md rule: prove every class against a recorded
tree). Next step is recording Home, Search, Library, Now Playing, and building tweaks from those.

**One pipeline.** `scripts/build_apk.sh stock.apk out.apk` does everything (decompile, boot hook,
ads, privacy, lyrics, audio, manifest, make_room, `apktool b`, mod dex, zipalign, sign, verify) and
ran end to end here (~4.5 min). `.github/workflows/build-android-apk.yml` runs the JVM tests and the
pipeline on a runner and uploads the APK as a workflow artifact (not a public release).

## Redesigned UI (glass) — first part built, untested on a device

Same rule as iOS: two looks, one switch ("Redesigned UI" in Taurus Mod, read at launch), and the
redesign needs the OS that can draw it. Liquid Glass doesn't exist on Android; the closest thing is a
backdrop blur, which needs `RenderEffect` (Android 12, API 31), so `Redesign.available()` holds it
there and the switch reads "Needs Android 12" below.

**How the glass works** (`Redesigned/.../GlassDrawable`): set as the background of a Spotify view, it
re-records the page behind it (`fragment_container`, the scrolling content in
`res/layout/vertical_main.xml`) into a `RenderNode`, blurs and saturates it with a `RenderEffect`,
clips it to a rounded shape (its own outline, so `clipToOutline` hosts keep their corners) and lays
a dark tint and a hairline highlight on top. `setTint` is ignored on purpose: Spotify tints the now
playing bar's background with the album colour (`getBackground().setTint(...)` in `p.xbr0`).
No smali patch: `Redesign` finds the views by resource name at runtime (resource names are not
obfuscated in this APK), from an `ActivityLifecycleCallbacks`.

What it changes, all proven against the APK's layouts:
- `navigation_bar` (the tab bar's container, `MainLayoutContentContainerView`): a floating glass
  pill (12 dp side, 4 dp vertical inset). Plain colour fills of its first two child levels are
  cleared. The tab items themselves are built in code (no layout XML; possibly Compose), so if they
  paint their own opaque surface the pill won't show — the view-tree recorder will tell.
- `now_playing_bar_layout` (the floating `MotionLayout`, `@drawable/floating_layout_bg`): glass card
  with the bar's own corner radius (`floating_now_playing_bar_corner_radius`).
- `bottom_gradient`, `bottom_gradient_window_insets`, `bottom_gradient_black_fade`: alpha 0 (not
  visibility: other views are constrained to them), re-applied each frame since Spotify animates them.

Redraw: the glass refreshes on every scroll and on every frame something else changed; the one frame
its own invalidation causes is skipped, otherwise it would redraw forever and drain the battery. If
the blur ever throws, it switches itself off and keeps the tint (never takes Spotify down).

Not yet (the iOS redesign has more): glass search field, the redesigned player and lyrics page,
decluttered Home, Library with one large title, Music-app style playlist/album/artist pages, accent
colour. Those need recorded trees of those screens first.

## Player features — built, untested on a device

One watcher for every feature that wants to know what plays (`Shared/.../player/PlayerWatch.java`),
fed by `scripts/patch_player.py`:

- `com.spotify.player.model.AutoValue_PlayerState` keeps its name (the player model is public API).
  Its private constructor ends in `sput-object p0` into `Captured.playerState`; classes2 has no free
  method slot, so a field write, read once a second by PlayerWatch through reflection (`track()`,
  `isPlaying()`, `isPaused()`, `positionAsOfTimestamp()`; Spotify's Optional is unwrapped through its
  only instance field). The ContextTrack's metadata carries `artist_uri`, `artist_uri:1`, … and the names.
- Every framework `MediaSession.setMetadata` call stores the session in `Captured.session`, so
  `PlayerControl.skipToNext` goes through Spotify's own session (media key as the fallback).
- `com.spotify.playbacknative.AudioTrackAdapterImpl(AudioTrack)` calls `SpeedPitch.onTrack` (classes10
  has room); `PlaybackParams` then time-stretch or resample Spotify's output. When Spotify renders
  through Oboe (`AudioDriver.sUsingOboe`, chosen in native code) there is no AudioTrack and the page says so.

On top: Blocked artists (skipped as they start, at most 8 in a row), Listening stats (a play counts at
30 s or half a short track; `files/taurus/plays.tsv`; Spotify's data export imports in both shapes),
Speed and pitch (pitch follows speed by default). Mod Settings also gained the update check (the rolling
pre-release's notes end in `Commit: <sha>`, compared with `BuildInfo.COMMIT` written by
`build_mod_dex.sh`), backup/restore/reset as one JSON file, Restart Spotify, and the welcome page on the
first launch. Sub pages are the same SettingsActivity with a `page` extra, so the manifest is unchanged.

## Lyrics sources — built, untested on a device

Ported from iOS `Shared/LyricsSources`: Musixmatch (`macro.subtitles.get` by `track_spotify_id`, the
anonymous app token kept in `files/taurus/musixmatch-token`; richsync → word timing, subtitles → lines,
plain → untimed), NetEase (search by title and lead artist within 3 s of the length, `yrc` word timing)
and LRCLIB. `LyricsSources` walks them in the user's order (`lyrics_sources`, e.g. `musixmatch,-netease,lrclib`),
the first with timed lyrics answering, and starts the walk in `LyricsHook.noteTrack` (Spotify's
has_lyrics check) so the answer is ready when the request comes. `LyricsHook.wrap` now does
`map(Upgrade)` (word-timed lyrics over Spotify's own line-timed ones, Spotify's `syncType_` read by its
proto field name) and `onErrorResumeNext(Fallback)`.

Spotify 9.2.2 shows word timing from `SYLLABLE_SYNCED` (2) lines: each line's `syncData` are
(startTimeMs, endTimeMs, numChars), and the app adds numChars up to find each syllable's end (p/wgh), so
the syllables must tile the line's text, spaces included. Translation is field 5 (language, lines).

## Audio chain and music haptics — built, untested on a device

From Android 9 the presets run through `DynamicsProcessing` on Spotify's session (`audio/DynamicsChain.java`):
15 pre-EQ bands at the iOS centres (edges at the geometric middles), the bass boost folded in as a shelf,
a one-band compressor for Late night, a limiter always, the headroom as input gain. Below 9, or if the
device refuses it, the system Equalizer and BassBoost as before. Music haptics (`haptics/`) put a
`Visualizer` on the same session (RECORD_AUDIO, which Spotify declares, asked for from Mod Settings) and
`BeatDetector` finds kicks in 40–150 Hz against a running average; a hit is a one-shot vibration scaled by
the strength. Sessions come from Spotify's AudioEffectsListener and, as a fallback, from the AudioTrack
handed to SpeedPitch (`Effects.adopt`, newest two kept).

## Hide upsells and the blocked counters — built, untested on a device

Premium prompts come over Retrofit, not Esperanto: the client messaging platform (Pendragon
`ClientMessageService/FetchMessage*`), `upsell/v1/{should,batch-should,contextual}-upsell`,
`sellout/v2/upsell/` and `PremiumMarketingUpsellService`. `patch_upsell.py` finds Retrofit by its
"API declarations must be interfaces." string and its proxy InvocationHandler by the field of that type,
and puts a `RetrofitGate.gate` lookup (a Map, since classes2's method table is full and Map.get is already
referenced there) at the top of `invoke`. `adblock/RetrofitGate.java` reads the path from the method's
annotation toString and answers the response proto's `DEFAULT_INSTANCE`: directly for suspend funs,
through `just()` for Rx types. Anything it can't answer that way passes. The ad and privacy gates bump
`adblock/Counters` fields (sget/add-int/sput); the counts reach preferences when an activity pauses, and
Mod Settings > Blocked so far shows them.

## Spotify flags — built, untested on a device

Every remote-config boolean goes through one obfuscated interface (`a(String, Enum)`, `b(int, int, int,
String)`, `c(String, boolean)`), with an implementation per configuration snapshot (`p/hw61`, `p/qau` in
9.2.2). `patch_flags.py` finds the interface by those three signatures and puts, at the top of each
implementation's boolean method, a `Flags.gate.put(key, inCodeDefault)` (Map.put and
Boolean.booleanValue are already referenced in those dex files) and keeps the parser in `Flags.parser`.
`flags/Flags.java` records every key with its default, answers Ad Block's and Hide upsells' forced flags
and the user's overrides (`flag.<key>` in the mod's preferences), and reads a live value by calling the
parser itself with both defaults. Mod Settings > Spotify flags: Labs, the forced ones, search.

## Concerts, lyrics for local songs, font — built, untested on a device

- `concerts/Concerts.java` ports the iOS fetch: Songkick's public search page (the slug must be the
  artist's very name), the calendar page's JSON-LD events, Bandsintown if Songkick doesn't answer; kept 6
  hours, 10 minutes of quiet after a 429. Mod Settings > Concerts shows them for the artists playing now
  (Android has no artist-page hook yet, so no card on the artist page).
- `lyrics/LocalLyrics.java`: an .lrc file linked to a `spotify:local:` URI (files/taurus/local-lyrics),
  read along on Mod Settings > Lyrics for local songs, since Spotify shows no lyrics for local files.
- `fonts/AppFont.java`: a system family or an imported .ttf/.otf, put on every TextView of each activity
  window on global layout at the weight and slant it had; private-use glyphs (icon fonts) are left alone.
  Compose text keeps Spotify's font.

## Edit info, meanings, vibration on controls — built, untested on a device

- Edit info: `patch_track_edits.py` puts a `TrackEdits.gate.get(metadata)` before both framework
  `MediaSession.setMetadata` calls (each the last thing its method does, so v0 is free; Map.get is already
  referenced). `edits/TrackEdits.java` answers an edited copy for the song playing (title, artist, album,
  cover), and re-pushes through the captured session when a song starts or an edit is saved. Android's now
  playing shows it; Spotify's own screens don't (no hook there yet).
- Meanings: `lyrics/Meanings.java` ports the iOS Genius lookup (public search, referents pages). Mod
  Settings > Meanings lists them for the song playing, filtered by artist / editors / everyone. The iOS
  bubbles on the karaoke lines wait for an Android lyrics view.
- Vibration on controls: `haptics/ControlHaptics.java` wraps each activity's Window.Callback and, after
  the touch is handled, ticks when the lifted finger is on a control named play_pause_button,
  next_button, previous_button, shuffle_button, repeat_button, heart_button, seek_*_button and the like
  (resource names this build keeps). The full player is Compose (its buttons only carry test tags such as
  "play_pause_button" in the smali), so `patch_commands.py` also hands the construction of the player's
  AutoValue commands (Pause, Resume, SkipToNextTrack, SkipToPrevTrack, SetShufflingContext,
  SetRepeatingContext, SetRepeatingTrack; all in classes10, which references Map.put) to
  `ControlHaptics.gate.put(cmd, cmd)`, right after the super call, in a local of its own. A command ticks
  only within 600 ms of a finger lifted in Spotify's window (`lastUp` is set before the touch goes in,
  since Compose clicks inside the dispatch) and not when the tap already ticked, so Bluetooth, the
  notification and the car stay silent. The heart of the Compose player sends no command: no tick there.

## AMOLED black and the accent colour — built, untested on a device

- `look/Palette.java` maps a colour: neutral greys #030303..#191919 (the iOS AMOLED range) to black,
  #1ED760 / #1DB954 (the iOS accent's two greens) to the accent, alpha kept. Native look: "AMOLED black"
  switch and "Accent colour" (keys `amoled`, `accent`). The redesign is black throughout with its own
  `redesign_accent`, as on iOS. Read at launch.
- Views: `make_palette.py` writes every such colour of Spotify's resource table, per values-* folder,
  with its original value, plus aapt2 `--stable-ids` from public.xml; build_apk.sh links it and ships the
  table as `assets/taurus_palette.arsc` (60 values: 32 greys, 28 greens). At launch Palette rewrites the
  colour Res_values of a copy and lays it over Spotify's with a ResourcesLoader (Android 11+), on the
  application's resources and each activity's in onActivityPreCreated. Same configs as Spotify's, so the
  loader wins.
- Compose: `patch_palette.py` turns each `const-wide vN, 0xffRRGGBBL` (and the few `const vN` ints) of
  those colours into `sget-wide vN, Palette;->wRRGGBB:J` (102 sites in 38 files); the field list is read
  from Palette.java. Field references only.
- Not reached: colours Spotify computes, other greens (pressed states), gradients built from album art.

## Open questions for later (not now)

- Audio effects: `vendor/audio` (libbs2b, wdl/eel2) is portable C/C++ — likely buildable for Android
  via the NDK and loaded as a `.so` through JNI, but unconfirmed until step 2 is done.
- Update cadence: Spotify's Android app updates on its own schedule, separate from the iOS side;
  the build pipeline needs to tolerate a new APK without a full rewrite, same as the iOS side
  tracks one pinned Spotify version at a time.
