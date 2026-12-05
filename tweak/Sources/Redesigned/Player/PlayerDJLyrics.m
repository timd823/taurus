// DJ has its own element units and cannot use the regular player's cover/title layout, so its lyrics
// get a surface of their own. It sits where the DJ's artwork and talking visual are, between the DJ's
// header and its title, so the header, the title, the slider, the controls and the footer stay as they
// are and keep working, the way the regular player keeps its controls under its lyrics. The artwork
// shows through blurred and the edges fade into the player, rather than a black sheet over everything.
//
// The blur is heavy and darkened, as the regular player keeps its background dark enough for white text:
// the DJ's artwork is often bright. Its edges fade through masks on the blur and the dim themselves: a
// mask on a view above a UIVisualEffectView stops it from blurring, which left the artwork clear behind
// the lyrics and drew a black frame for an instant as the surface came up.
#import "Core/SGCore.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Player.h"

// The surface never reaches below this share of the window: the DJ's title starts at about two thirds.
static const CGFloat kLowestShare = 0.64;
static const CGFloat kFade = 28;
// How dark the surface gets over the blur, and how long it takes to come up.
static const CGFloat kDim = 0.38;
static const NSTimeInterval kAppear = 0.25;

static __weak UIView *sg_djHeaderUnit, *sg_djInformationUnit, *sg_djHeadUnit;

// A view whose layer is a gradient, to fade the edges of what it masks.
@interface SGRDJLyricsFade : UIView
- (void)fitTo:(CGRect)bounds;
@end

@implementation SGRDJLyricsFade
+ (Class)layerClass { return CAGradientLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    ((CAGradientLayer *)self.layer).colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor,
                                               (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    return self;
}

// A mask is outside the view tree and gets no layout pass of its own, so the panel sizes it here.
- (void)fitTo:(CGRect)bounds {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.frame = bounds;
    CGFloat edge = bounds.size.height > 0 ? MIN(0.25, kFade / bounds.size.height) : 0;
    ((CAGradientLayer *)self.layer).locations = @[@0, @(edge), @(1 - edge), @1];
    [CATransaction commit];
}
@end

@interface SGRDJLyricsPanel : UIView <SGPlayerStateObserver>
@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic, strong) UIView *dim;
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

    // Without an effect until it is shown: the blur comes in by its effect, never by an alpha, which a
    // UIVisualEffectView draws as a grey sheet instead of a blur.
    _blur = [[UIVisualEffectView alloc] initWithEffect:nil];
    _blur.frame = self.bounds;
    _blur.maskView = [[SGRDJLyricsFade alloc] initWithFrame:self.bounds];
    [self addSubview:_blur];

    _dim = [[UIView alloc] initWithFrame:self.bounds];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:kDim];
    _dim.userInteractionEnabled = NO;
    _dim.alpha = 0;
    _dim.maskView = [[SGRDJLyricsFade alloc] initWithFrame:self.bounds];
    [self addSubview:_dim];

    UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(closeLyrics)];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [self addGestureRecognizer:down];

    _lines = [[SGRKaraokeView alloc] initWithFrame:CGRectZero];
    [self addSubview:_lines];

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
    // Soft top and bottom edges, so the surface melts into the DJ's header and title.
    for (UIView *view in @[self.blur, self.dim]) {
        view.frame = self.bounds;
        [(SGRDJLyricsFade *)view.maskView fitTo:view.bounds];
    }
    self.lines.frame = self.bounds;
    self.status.frame = CGRectInset(self.bounds, 32, 0);
}

- (void)appear {
    self.lines.alpha = 0;
    self.status.alpha = 0;
    [UIView animateWithDuration:kAppear delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.blur.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterialDark];
        self.dim.alpha = 1;
        self.lines.alpha = 1;
        self.status.alpha = 1;
    } completion:nil];
}

- (void)updateStatus {
    NSString *track = SGKaraokePlayingTrack();
    BOOL hasLines = [SGKaraokeLinesForTrack(track) count] > 0;
    self.lines.hidden = !hasLines;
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
