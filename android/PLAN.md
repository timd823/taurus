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
| `App/` | the mod's own settings screen | a plain Activity added wholesale, not a patch — simplest to scaffold once a hook exists to launch it from somewhere in Spotify's UI |

No `Redesigned/` yet, per the scope decision above.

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

**Branch (`io.branch.referral`) has no equivalent manifest-only killswitch** — its SDK needs an
explicit `Branch.disableTracking(true)` code call, and its entry class wasn't found at the
expected smali path in this build (worth re-checking whether Spotify's Android app actually calls
into it at all, or it's a vestigial dependency), so it's left alone for now rather than guessed at
without a device to verify against.

Comscore, Segment and Google Analytics/Ads/Doubleclick (also covered by iOS's `Privacy.x`) don't
have manifest-level opt-outs the way Firebase/Facebook do — if they turn out to be live in this
build at all, blocking them needs the same request-fingerprinting approach as the ad calls, not
this one. Not attempted yet.

## Open questions for later (not now)

- Audio effects: `vendor/audio` (libbs2b, wdl/eel2) is portable C/C++ — likely buildable for Android
  via the NDK and loaded as a `.so` through JNI, but unconfirmed until step 2 is done.
- Update cadence: Spotify's Android app updates on its own schedule, separate from the iOS side;
  the build pipeline needs to tolerate a new APK without a full rewrite, same as the iOS side
  tracks one pinned Spotify version at a time.
