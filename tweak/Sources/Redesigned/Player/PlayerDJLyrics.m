// DJ has its own element units and cannot use the regular player's cover/title layout.
// Keep its lyrics on an independent surface so the footer button always has a destination.
#import "Core/SGCore.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Player.h"

@interface SGRDJLyricsPanel : UIView <SGPlayerStateObserver>
@property (nonatomic, strong) SGRKaraokeView *lines;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, weak) UIView *footer;
@end

static __weak SGRDJLyricsPanel *sg_djLyricsPanel;

@implementation SGRDJLyricsPanel

- (instancetype)initWithFrame:(CGRect)frame footer:(UIView *)footer {
    if (!(self = [super initWithFrame:frame])) return nil;
    _footer = footer;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.94];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    close.tintColor = UIColor.whiteColor;
    close.accessibilityLabel = @"Close lyrics";
    [close addTarget:self action:@selector(closeLyrics) forControlEvents:UIControlEventTouchUpInside];
    close.tag = 71;
    [self addSubview:close];

    UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(closeLyrics)];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [self addGestureRecognizer:down];

    UILabel *heading = [UILabel new];
    heading.text = @"Lyrics";
    heading.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    heading.textColor = UIColor.whiteColor;
    heading.textAlignment = NSTextAlignmentCenter;
    heading.tag = 72;
    [self addSubview:heading];

    _lines = [[SGRKaraokeView alloc] initWithFrame:CGRectZero];
    [self addSubview:_lines];

    _status = [UILabel new];
    _status.textColor = [UIColor colorWithWhite:1 alpha:0.75];
    _status.font = [UIFont systemFontOfSize:16];
    _status.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_status];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(linesChanged:) name:SGKaraokeLinesDidChangeNotification object:nil];
    SGAddPlayerStateObserver(self);
    [self updateStatus];
    return self;
}

// The panel fills the DJ player, but its original footer remains visible underneath. Let that footer
// receive touches so tapping the same Lyrics glyph closes the panel, just as it does for a normal song.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *footer = self.footer;
    if (footer.window == self.window) {
        CGRect footerFrame = [self convertRect:footer.bounds fromView:footer];
        if (CGRectContainsPoint(footerFrame, point)) return nil;
    }
    return [super hitTest:point withEvent:event];
}

- (BOOL)accessibilityPerformEscape {
    [self closeLyrics];
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat top = self.safeAreaInsets.top;
    CGFloat bottom = self.safeAreaInsets.bottom;
    [self viewWithTag:71].frame = CGRectMake(16, top + 8, 48, 48);
    [self viewWithTag:72].frame = CGRectMake(80, top + 8, MAX(0, self.bounds.size.width - 160), 48);
    CGRect area = CGRectMake(0, top + 64, self.bounds.size.width,
                             MAX(0, self.bounds.size.height - top - bottom - 72));
    self.lines.frame = area;
    self.status.frame = CGRectInset(area, 20, 0);
}

- (void)updateStatus {
    NSString *track = SGKaraokePlayingTrack();
    BOOL hasLines = [SGKaraokeLinesForTrack(track) count] > 0;
    self.lines.hidden = !hasLines;
    self.status.hidden = hasLines;
    self.status.text = !track ? @"No track is playing" :
        (SGKaraokeLooking(track) ? @"Loading lyrics…" : @"No lyrics found for this track");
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

void SGRDJLyricsToggle(UIView *footer) {
    if (SGRDJLyricsOpen()) { SGRDJLyricsDismiss(); return; }
    UIWindow *window = footer.window;
    if (!window) return;
    SGRDJLyricsPanel *panel = [[SGRDJLyricsPanel alloc] initWithFrame:window.bounds footer:footer];
    sg_djLyricsPanel = panel;
    [window addSubview:panel];
    NSString *track = SGKaraokePlayingTrack();
    if (track.length && !SGKaraokeLinesForTrack(track) && !SGKaraokeLooking(track)) SGKaraokeRequestLyrics(track);
    [panel updateStatus];
    SGRPlayerLyricsChanged();
    SGLog(@"redesign DJ: lyrics opened for %@", track);
}
