#!/bin/sh
# Builds the Taurus AI harness for the simulator: the page, the chat and the engine as they are in the tweak, the
# Settings/ framework and the Saved Queues views under them, stubs.m for Spotify.
set -e
cd "$(dirname "$0")"
SRC=$(cd ../../tweak/Sources && pwd)
AI="$SRC/Shared/TaurusAI"
OUT=build
rm -rf "$OUT"; mkdir -p "$OUT/TaurusAIHarness.app"

SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun -sdk iphonesimulator clang -target "$(uname -m)-apple-ios17.0-simulator" -fobjc-arc -g -O0 \
    -I"$SRC" -isysroot "$SDK" -Wall -Wno-deprecated-declarations \
    main.m stubs.m \
    "$AI"/ChatPage.m "$AI"/ChatViews.m "$AI"/SGAIAccounts.m "$AI"/SGAIAccountsPage.m "$AI"/SGAIProviders.m "$AI"/SGAIOpenRouter.m "$AI"/SGAIAnswer.m "$AI"/SGAICatalog.m "$AI"/SGAIChat.m "$AI"/SGAICommands.m "$AI"/SGAIEngine.m \
    "$AI"/SGAIModel.m "$AI"/SGAIPool.m "$AI"/SGAISettings.m "$AI"/SGAIThemes.m "$AI"/SGAIThought.m "$AI"/SGAIWish.m \
    "$SRC"/Shared/AdBlock/Protobuf.m "$SRC"/Shared/Queues/SGQueueViews.m "$SRC"/Shared/Queues/SGQueueStore.m \
    "$SRC"/Settings/SGPage.m "$SRC"/Settings/SGPageStyle.m "$SRC"/Settings/SGModPage.m "$SRC"/Settings/SGGlowSwitch.m \
    "$SRC"/Core/SGLog.m "$SRC"/Core/SGPrefs.m "$SRC"/Core/SGViewTree.m "$SRC"/Core/SGFlagForce.m "$SRC"/Core/SGUIMode.m "$SRC"/Core/SGGlass.m \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation -framework Security -framework AuthenticationServices \
    -o "$OUT/TaurusAIHarness.app/TaurusAIHarness"

cat > "$OUT/TaurusAIHarness.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TaurusAIHarness</string>
<key>CFBundleIdentifier</key><string>com.taurus.aiharness</string>
<key>CFBundleName</key><string>TaurusAIHarness</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UILaunchScreen</key><dict/>
</dict></plist>
PLIST
echo "built $OUT/TaurusAIHarness.app"
