# taurus-ai

Taurus AI's chat page (`Shared/TaurusAI/`) in a navigation controller, with the real chat and engine behind it. `stubs.m`
answers for Spotify: songs for a title, nothing else, so no network and no account are needed. Two plain views stand in for
Spotify's tab bar and now playing bar.

    ./build.sh
    xcrun simctl install booted build/TaurusAIHarness.app
    xcrun simctl launch booted com.taurus.aiharness de say=hardtekk

Arguments: `de` or `en` (the language), `slow` (answers take a minute), `offline`, then actions played one after the other,
1.5 s apart: `say=<message>`, `chip=<n>`, `all` (Show All), `key` (the keyboard up), `type=<text>`, `press=<Play|Shuffle|...>` and `song=<n>` (a tap on the last card), `settings`, `row=<n>` (a row of the first section tapped), `scroll=<y>`.
`signedin` starts it signed in to a made-up Gemini.

What the player would have been told goes into `Documents/told`; `pictures.sh` fails when a tap or message told it something else.

`.github/workflows/taurus-ai-page.yml` takes pictures of a few of these on every push that changes the page or this folder.
