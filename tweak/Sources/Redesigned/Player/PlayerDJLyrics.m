// DJ has its own element units and cannot use the regular player's cover/title layout, so its lyrics
// get a surface of their own. It sits where the DJ's artwork and talking visual are, between the DJ's
// header and its title, so the header, the title, the slider, the controls and the footer stay as they
// are and keep working, the way the regular player keeps its controls under its lyrics.
//
// The surface draws nothing of its own behind the lines. While it is open the player's background, which the DJ
// shares (the Animated clip, the Fill artwork or whichever is chosen), blurs exactly as it does under the regular
// player's lyrics: SGRPlayerBackgroundUnderLyrics() counts the DJ's lyrics too, and SGRPlayerLyricsChanged() runs
// on opening and closing. An own field drawn here only made a coloured window in the middle of a sharp screen.
//
// The lines sit in a holder of their own: the karaoke view turns every sibling it has transparent while it
// shows (it hides Spotify's own lyrics that way on the lyrics page).
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Player.h"

// The surface never reaches below this share of the window: the DJ's title starts at about two thirds.
static const CGFloat kLowestShare = 0.64;
static const CGFloat kFade = 28;
static const NSTimeInterval kAppear = 0.25;

static __weak UIView *sg_djHeaderUnit, *sg_djInformationUnit, *sg_djHeadUnit;

@interface SGRDJLyricsPanel : UIView <SGPlayerStateObserver>
@property (nonatomic, strong) CAGradientLayer *fade;
@property (nonatomic, strong) UIView *linesHolder;
@property (nonatomic, strong) SGRKaraokeView *lines;
@property (nonatomic, strong) UILabel *status;
- (void)appear;
@end

static __weak SGRDJLyricsPanel *sg_djLyricsPanel;

// Where a DJ unit is in the window, or the null rect when it is not on screen with a size.
static CGRect unitFrame(UIView *unit, UIWindow *window) {
    if (!unit || unit.window != window || unit.hidden || unit.alpha < 0.01 || unit.bounds.size.height < 1) return CGRectNull;
    return [unit convertRect:unit.bounds toView:window];
}

static CGRect panelFrame(UIWindow *window) {
    CGRect bounds = window.bounds;
    CGFloat height = bounds.size.height;
    CGFloat top = window.safeAreaInsets.top + 64;
    CGRect header = unitFrame(sg_djHeaderUnit, window);
    if (!CGRectIsNull(header) && CGRectGetMaxY(header) < height * 0.3) top = CGRectGetMaxY(header) + 4;
    CGFloat bottom = round(height * kLowestShare);
    UIView *units[] = {sg_djInformationUnit, sg_djHeadUnit};
    for (int i = 0; i < 2; i++) {
        CGRect frame = unitFrame(units[i], window);
        // A unit high up is the artwork's or the visual's, which the lyrics are meant to cover.
        if (CGRectIsNull(frame) || CGRectGetMinY(frame) < height * 0.4) continue;
        bottom = MIN(bottom, CGRectGetMinY(frame) - 4);
    }
    return CGRectMake(0, top, bounds.size.width, MAX(0, bottom - top));
}

@implementation SGRDJLyricsPanel

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.backgroundColor = UIColor.clearColor;

    // Soft top and bottom edges, so the surface melts into the DJ's header and title.
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor,
                     (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    self.layer.mask = _fade;

    UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(closeLyrics)];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [self addGestureRecognizer:down];

    _linesHolder = [[UIView alloc] initWithFrame:self.bounds];
    _linesHolder.backgroundColor = UIColor.clearColor;
    [self addSubview:_linesHolder];
    _lines = [[SGRKaraokeView alloc] initWithFrame:CGRectZero];
    [_linesHolder addSubview:_lines];

    _status = [UILabel new];
    _status.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    _status.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _status.textAlignment = NSTextAlignmentCenter;
    _status.numberOfLines = 0;
    [self addSubview:_status];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(linesChanged:) name:SGKaraokeLinesDidChangeNotification object:nil];
    SGAddPlayerStateObserver(self);
    [self updateStatus];
    return self;
}

- (BOOL)accessibilityPerformEscape {
    [self closeLyrics];
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fade.frame = self.bounds;
    CGFloat edge = size.height > 0 ? MIN(0.25, kFade / size.height) : 0;
    self.fade.locations = @[@0, @(edge), @(1 - edge), @1];
    [CATransaction commit];
    self.linesHolder.frame = self.bounds;
    self.lines.frame = self.linesHolder.bounds;
    self.status.frame = CGRectInset(self.bounds, 32, 0);
}

// The lines come up as the background blurs under them.
- (void)appear {
    self.alpha = 0;
    [UIView animateWithDuration:kAppear delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.alpha = 1;
    } completion:nil];
}

- (void)updateStatus {
    NSString *track = SGKaraokePlayingTrack();
    BOOL hasLines = [SGKaraokeLinesForTrack(track) count] > 0;
    self.lines.hidden = !hasLines;
    self.linesHolder.hidden = !hasLines;
    self.status.hidden = hasLines;
    // With no song, the DJ is talking between them.
    self.status.text = !track ? @"The DJ is talking.\nThe lyrics come with the next song." :
        (SGKaraokeLooking(track) ? @"Loading lyrics…" : @"No lyrics found for this song");
}

- (void)linesChanged:(NSNotification *)note {
    if ([note.object isEqual:SGKaraokePlayingTrack()]) [self updateStatus];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *track = SGKaraokePlayingTrack();
    if (track.length && !SGKaraokeLinesForTrack(track) && !SGKaraokeLooking(track)) SGKaraokeRequestLyrics(track);
    [self updateStatus];
}

- (void)closeLyrics { SGRDJLyricsDismiss(); }

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end

BOOL SGRDJLyricsOpen(void) { return sg_djLyricsPanel.window != nil; }

BOOL SGRPlayerBackgroundUnderLyrics(void) { return SGRPlayerLyricsOpen() || SGRDJLyricsOpen(); }

void SGRDJLyricsDismiss(void) {
    [sg_djLyricsPanel removeFromSuperview];
    SGRPlayerLyricsChanged();
}

void SGRDJLyricsLayout(void) {
    SGRDJLyricsPanel *panel = sg_djLyricsPanel;
    UIWindow *window = panel.window;
    if (!window) return;
    CGRect frame = panelFrame(window);
    if (!CGRectEqualToRect(panel.frame, frame)) panel.frame = frame;
}

void SGRDJLyricsNoteUnit(UIViewController *unit) {
    UIView *view = unit.viewIfLoaded;
    if (!view) return;
    NSString *name = NSStringFromClass(unit.class);
    if ([name containsString:@"DJMHeaderElements"]) sg_djHeaderUnit = view;
    else if ([name containsString:@"DJMInformationUnit"]) sg_djInformationUnit = view;
    else if ([name containsString:@"DJMHeadUnit"]) sg_djHeadUnit = view;
    SGRDJLyricsLayout();
}

void SGRDJLyricsToggle(UIView *footer) {
    if (SGRDJLyricsOpen()) { SGRDJLyricsDismiss(); return; }
    UIWindow *window = footer.window;
    if (!window) return;
    SGRDJLyricsPanel *panel = [[SGRDJLyricsPanel alloc] initWithFrame:panelFrame(window)];
    sg_djLyricsPanel = panel;
    [window addSubview:panel];
    NSString *track = SGKaraokePlayingTrack();
    if (track.length && !SGKaraokeLinesForTrack(track) && !SGKaraokeLooking(track)) SGKaraokeRequestLyrics(track);
    [panel updateStatus];
    [panel appear];
    SGRPlayerLyricsChanged();
    SGLog(@"redesign DJ: lyrics opened for %@ in %@", track, NSStringFromCGRect(panel.frame));
}
