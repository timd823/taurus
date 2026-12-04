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

**Still waiting on the actual Spotify `9.2.2.2593` APK** to go any further — decompiling, mapping
and the no-op proof (milestones 2 and 3) all need it.

## Open questions for later (not now)

- Audio effects: `vendor/audio` (libbs2b, wdl/eel2) is portable C/C++ — likely buildable for Android
  via the NDK and loaded as a `.so` through JNI, but unconfirmed until step 2 is done.
- Update cadence: Spotify's Android app updates on its own schedule, separate from the iOS side;
  the build pipeline needs to tolerate a new APK without a full rewrite, same as the iOS side
  tracks one pinned Spotify version at a time.
