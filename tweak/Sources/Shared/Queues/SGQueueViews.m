#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGQueueViews.h"

#pragma mark - covers

static NSCache<NSString *, UIImage *> *sg_images;
static NSMutableDictionary<NSString *, NSMutableArray *> *sg_waiting;

// Drawn at the size it shows at, so a list of covers does not hold a 640 px picture for each 48 pt one.
static UIImage *fitted(UIImage *image, CGFloat points) {
    if (!image || points <= 0) return image;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(points, points) format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        // A cover that is not square fills the square, its middle shown.
        CGSize source = image.size;
        CGFloat scale = MAX(points / MAX(source.width, 1), points / MAX(source.height, 1));
        CGSize drawn = CGSizeMake(source.width * scale, source.height * scale);
        [image drawInRect:CGRectMake((points - drawn.width) / 2, (points - drawn.height) / 2, drawn.width, drawn.height)];
    }];
}

void SGQueueImage(NSString *address, CGFloat points, void (^done)(UIImage *image)) {
    if (!address.length) {
        done(nil);
        return;
    }
    if (!sg_images) {
        sg_images = [NSCache new];
        sg_images.countLimit = 400;
        sg_waiting = [NSMutableDictionary dictionary];
    }
    NSString *key = [NSString stringWithFormat:@"%.0f|%@", points, address];
    UIImage *kept = [sg_images objectForKey:key];
    if (kept) {
        done(kept);
        return;
    }
    NSMutableArray *waiting = sg_waiting[key];
    if (waiting) {
        [waiting addObject:[done copy]];
        return;
    }
    sg_waiting[key] = [NSMutableArray arrayWithObject:[done copy]];
    void (^finish)(UIImage *) = ^(UIImage *image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (image) [sg_images setObject:image forKey:key];
            NSArray *callbacks = sg_waiting[key];
            [sg_waiting removeObjectForKey:key];
            for (void (^callback)(UIImage *) in callbacks) callback(image);
        });
    };
    NSURL *url = [NSURL URLWithString:address];
    if (!url) {
        finish(nil);
        return;
    }
    if (url.isFileURL) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            NSData *data = [NSData dataWithContentsOfURL:url];
            finish(fitted(data ? [UIImage imageWithData:data] : nil, points));
        });
        return;
    }
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        finish(fitted(data.length ? [UIImage imageWithData:data] : nil, points));
    }] resume];
}

@implementation SGQueueArtworkView {
    UIImageView *_image, *_placeholder;
    CGFloat _placedSide, _loadedSide;
    NSArray<NSString *> *_addresses;
    NSUInteger _token;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _placeholder = [UIImageView new];
    _placeholder.contentMode = UIViewContentModeCenter;
    _placeholder.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
    [self addSubview:_placeholder];
    _image = [UIImageView new];
    _image.contentMode = UIViewContentModeScaleAspectFill;
    _image.clipsToBounds = YES;
    [self addSubview:_image];
    self.cornerRadius = 8;
    self.isAccessibilityElement = NO;
    return self;
}

- (void)setCornerRadius:(CGFloat)cornerRadius {
    _cornerRadius = cornerRadius;
    self.layer.cornerRadius = cornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _image.frame = self.bounds;
    _placeholder.frame = self.bounds;
    CGFloat side = self.bounds.size.width;
    if (side != _placedSide) {
        _placedSide = side;
        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:MAX(12, side * 0.3) weight:UIImageSymbolWeightMedium];
        _placeholder.image = [UIImage systemImageNamed:@"music.note.list" withConfiguration:config];
    }
    // Covers are drawn at the size they show at: asked for before the view had its size, they are asked again.
    if (_addresses.count && side >= 1 && fabs(side - _loadedSide) > 0.5) [self loadCovers];
}

// Four different covers make a square of four, as the Music app draws a playlist of several albums; fewer show the
// first. Each cover comes on its own; the square is drawn once all of them have answered.
- (void)showAddresses:(NSArray<NSString *> *)addresses {
    BOOL same = [addresses isEqualToArray:_addresses ?: @[]];
    // The same covers already drawn at this size: a table reloading its rows changes nothing.
    if (same && _image.image && fabs(self.bounds.size.width - _loadedSide) <= 0.5) return;
    _addresses = [addresses copy];
    if (!same) {
        _image.image = nil;
        _placeholder.hidden = NO;
    }
    [self loadCovers];
}

- (void)loadCovers {
    NSUInteger token = ++_token;
    CGFloat side = self.bounds.size.width;
    // Without a size yet there is nothing to draw at: layoutSubviews asks once there is one.
    _loadedSide = side >= 1 ? side : 0;
    if (!_addresses.count || side < 1) return;
    NSArray<NSString *> *addresses = _addresses;
    BOOL mosaic = addresses.count >= 4;
    NSArray<NSString *> *wanted = mosaic ? [addresses subarrayWithRange:NSMakeRange(0, 4)] : @[addresses.firstObject];
    CGFloat piece = mosaic ? ceil(side / 2) : side;
    NSMutableDictionary<NSNumber *, UIImage *> *got = [NSMutableDictionary dictionary];
    __block NSUInteger answers = 0;
    __weak SGQueueArtworkView *weakSelf = self;
    [wanted enumerateObjectsUsingBlock:^(NSString *address, NSUInteger index, BOOL *stop) {
        SGQueueImage(address, piece, ^(UIImage *image) {
            SGQueueArtworkView *view = weakSelf;
            if (!view || token != view->_token) return;
            if (image) got[@(index)] = image;
            if (++answers < wanted.count) return;
            [view showPieces:got mosaic:mosaic side:side];
        });
    }];
}

- (void)showPieces:(NSDictionary<NSNumber *, UIImage *> *)pieces mosaic:(BOOL)mosaic side:(CGFloat)side {
    if (!pieces.count) return;
    if (!mosaic || pieces.count < 4) {
        _image.image = pieces[@0] ?: pieces.allValues.firstObject;
    } else {
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.opaque = YES;
        CGFloat half = side / 2;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format];
        _image.image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            for (NSUInteger i = 0; i < 4; i++) [pieces[@(i)] drawInRect:CGRectMake((i % 2) * half, (i / 2) * half, half, half)];
        }];
    }
    _placeholder.hidden = YES;
}

- (void)showQueue:(SGSavedQueue *)queue {
    [self showAddresses:queue.artworks ?: @[]];
}

- (void)showTrack:(SGQueueTrack *)track {
    [self showAddresses:track.artwork.length ? @[track.artwork] : @[]];
}

@end

#pragma mark - the confirmation

void SGQueueHUD(NSString *symbol, NSString *text) {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
            if (candidate.isKeyWindow) window = candidate;
        }
    }
    if (!window) return;
    const CGFloat side = 156;
    UIVisualEffectView *hud = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
    hud.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    hud.frame = CGRectMake(0, 0, side, side);
    hud.center = CGPointMake(CGRectGetMidX(window.bounds), CGRectGetMidY(window.bounds));
    hud.layer.cornerRadius = 24;
    hud.layer.cornerCurve = kCACornerCurveContinuous;
    hud.clipsToBounds = YES;
    hud.userInteractionEnabled = NO;
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:50 weight:UIImageSymbolWeightSemibold];
    UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:config]];
    glyph.tintColor = [UIColor colorWithWhite:1 alpha:0.92];
    glyph.contentMode = UIViewContentModeCenter;
    glyph.frame = CGRectMake(0, 24, side, 66);
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    label.textColor = [UIColor colorWithWhite:1 alpha:0.92];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 2;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.8;
    label.frame = CGRectMake(12, 96, side - 24, 44);
    [hud.contentView addSubview:glyph];
    [hud.contentView addSubview:label];
    hud.alpha = 0;
    hud.transform = CGAffineTransformMakeScale(0.86, 0.86);
    [window addSubview:hud];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0 options:0 animations:^{
        hud.alpha = 1;
        hud.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.3 delay:1.2 options:UIViewAnimationOptionCurveEaseIn animations:^{
            hud.alpha = 0;
            hud.transform = CGAffineTransformMakeScale(0.94, 0.94);
        } completion:^(BOOL gone) {
            [hud removeFromSuperview];
        }];
    }];
}

#pragma mark - times

NSString *SGQueueClock(NSInteger ms) {
    NSInteger seconds = MAX(0, ms / 1000);
    if (seconds >= 3600) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)(seconds / 3600), (long)((seconds / 60) % 60), (long)(seconds % 60)];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}

NSString *SGQueueLength(NSInteger ms) {
    NSInteger minutes = (NSInteger)llround(MAX(0, ms) / 60000.0);
    if (minutes >= 60) {
        return minutes % 60 ? [NSString stringWithFormat:@"%ld hr %ld min", (long)(minutes / 60), (long)(minutes % 60)]
                            : [NSString stringWithFormat:@"%ld hr", (long)(minutes / 60)];
    }
    return [NSString stringWithFormat:@"%ld min", (long)MAX(1, minutes)];
}
