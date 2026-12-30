// Taurus AI (Mod Settings > Taurus AI, and its row in the side drawer), under either look: a chat that knows music.
// A theme, a mood, a song or an artist goes in, songs of Spotify's come out, ready to play, queue or save.
//
//     SGAIThemes.m    what it knows by itself: over a hundred themes, their names, searches and neighbours
//     SGAIWish.m      a message read, in German or English, without a language model
//     SGAIThought.m   what a language model may add to that, SGAIModel.m which one is asked
//     SGAIProviders.m ChatGPT, Claude, Gemini, Grok and OpenRouter: their requests, their models and which one a message needs
//     SGAIAccounts.m  the listener's keys for them, SGAIAccountsPage.m where they sign in
//     SGAIOpenRouter.m the sign-in in the browser that brings its own key
//     SGAICatalog.m   the requests to Spotify and the readers of what comes back
//     SGAIPool.m      the songs of many playlists weighed against each other
//     SGAIEngine.m    from a wish to an answer, SGAIAnswer.m its words
//     SGAISettings.m  "Werbung aus": which setting a message means, and what to say to it
//     SGAIChat.m      the chat, kept on the phone
//     SGAINetwork.m   the app's side: requests as the signed-in app, the listening log, what plays
//     SGAIPlay.m      playing, queueing and saving what it found
//     ChatViews.m     the pieces of the page, ChatPage.m the page
//
// No song is made up: the themes say what to look for, and playlists of people and of Spotify say which songs belong to
// it. A song many of them hold is what the theme is about.
#import <UIKit/UIKit.h>

UIViewController *SGTaurusAIPage(void);

@class SGAISetting;
// App/ fills this in: what the chat can switch, made anew whenever it is asked for (SGAISettings.h).
void SGTaurusAISetSettings(NSArray<SGAISetting *> *(^settings)(void));
