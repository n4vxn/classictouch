#import "IPCCoverFlowView.h"
#import "IPCMenuModels.h"
#import "IPCClassicTheme.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import "IPCThemeManager.h"
#import "IPCDeviceProfile.h"

static const CGFloat kCFSpringOmega = 15.0f;   // sqrt(225 / 1), damping 30 is critical
static const CGFloat kCFSettlePos = 0.0015f;
static const CGFloat kCFSettleVel = 0.01f;

@implementation IPCCoverFlowView

@synthesize delegate = _delegate;
@synthesize big = _big;

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.clipsToBounds = YES;
        _imageCache = [[NSMutableDictionary alloc] init];
        _cacheOrder = [[NSMutableArray alloc] init];
        _pendingDecodes = [[NSMutableSet alloc] init];
        _decodeQueue = [[NSOperationQueue alloc] init];
        [_decodeQueue setMaxConcurrentOperationCount:1];
        _targetIndex = 0;
        _pos = 0.0f;
        _vel = 0.0f;
        _lastCentered = -1;
        NSInteger i;
        for (i = 0; i < 9; i++) {
            CALayer *l = [[CALayer alloc] init];
            l.contentsGravity = kCAGravityResize;
            l.edgeAntialiasingMask = 0;
            l.hidden = YES;
            [self.layer addSublayer:l];
            _slots[i] = l;
            _slotIndex[i] = -1;
        }
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [IPCClassicTheme textDark];
        _titleLabel.font = [IPCClassicTheme nowTitleFont];
        _titleLabel.textAlignment = UITextAlignmentCenter;
        _titleLabel.layer.zPosition = 1000;
        [self addSubview:_titleLabel];
        _artistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _artistLabel.backgroundColor = [UIColor clearColor];
        _artistLabel.textColor = [IPCClassicTheme dim];
        _artistLabel.font = [IPCClassicTheme paneArtistFont];
        _artistLabel.textAlignment = UITextAlignmentCenter;
        _artistLabel.layer.zPosition = 1000;
        [self addSubview:_artistLabel];
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [_items release];
    [_decodeQueue cancelAllOperations];
    [_decodeQueue release];
    [_pendingDecodes release];
    [_placeholder release];
    [_imageCache release];
    [_cacheOrder release];
    [_titleLabel release];
    [_artistLabel release];
    if (_reflectionMask) CGImageRelease(_reflectionMask);
    [super dealloc];
}

- (NSInteger)selectedIndex { return _targetIndex; }

- (void)setItems:(NSArray *)items selectedIndex:(NSInteger)index {
    [_items release];
    _items = [items retain];
    _suppressTick = YES;
    NSInteger n = (NSInteger)[items count];
    if (n <= 0) index = 0;
    if (index < 0) index = 0;
    if (index >= n) index = n - 1;
    _targetIndex = index;
    _pos = (CGFloat)index;
    _vel = 0.0f;
    _lastCentered = -1;
    [self stop];
    [_imageCache removeAllObjects];
    [_cacheOrder removeAllObjects];
    NSInteger i;
    for (i = 0; i < 9; i++) _slotIndex[i] = -1;
    [self layoutForPosition:_pos];
    [self updateCentered];
    _suppressTick = NO;
}

- (void)setPlaceholderText:(NSString *)text {
    _titleLabel.text = text;
    _artistLabel.text = @"";
}

- (void)setBig:(BOOL)big {
    if (_big == big) return;
    _big = big;
    NSInteger i;
    for (i = 0; i < 9; i++) _slotIndex[i] = -1;
    [self layoutForPosition:_pos];
}

- (void)stepBy:(NSInteger)steps fast:(BOOL)fast {
    NSInteger n = (NSInteger)[_items count];
    if (n <= 0 || steps == 0) return;
    NSInteger next = _targetIndex + steps;
    if (next < 0) next = 0;
    if (next >= n) next = n - 1;
    if (next == _targetIndex) return;
    _targetIndex = next;
    if (fast) {
        _vel += (steps > 0 ? 2.5f : -2.5f);
        if (_vel > 18.0f) _vel = 18.0f;
        if (_vel < -18.0f) _vel = -18.0f;
    }
    [self startSpring];
}

- (void)startSpring {
    if (_link) return;
    _link = [[CADisplayLink displayLinkWithTarget:self
                                        selector:@selector(springTick:)] retain];
    _link.frameInterval = 2; // 30 fps baseline for armv6
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    _lastTimestamp = 0.0;
}

- (void)stop {
    if (_link) {
        [_link invalidate];
        [_link release];
        _link = nil;
    }
    _lastTimestamp = 0.0;
}

- (void)springTick:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    float dt = (_lastTimestamp > 0.0) ? (float)(now - _lastTimestamp) : (1.0f / 30.0f);
    _lastTimestamp = now;
    if (dt > 0.05f) dt = 0.05f;

    float x0 = (float)(_pos - (CGFloat)_targetIndex);
    float v0 = (float)_vel;
    float e = expf(-kCFSpringOmega * dt);
    float b = v0 + kCFSpringOmega * x0;
    float x1 = e * (x0 + b * dt);
    float v1 = e * (v0 - kCFSpringOmega * b * dt);

    _pos = (CGFloat)_targetIndex + (CGFloat)x1;
    _vel = (CGFloat)v1;

    [self layoutForPosition:_pos];
    [self updateCentered];

    if (fabsf(x1) < kCFSettlePos && fabsf(v1) < kCFSettleVel) {
        _pos = (CGFloat)_targetIndex;
        _vel = 0.0f;
        [self layoutForPosition:_pos];
        [self updateCentered];
        [self stop];
    }
}

#pragma mark - Rendering

- (CGImageRef)reflectionMaskForSize:(NSInteger)size refl:(NSInteger)refl {
    if (_reflectionMask && _maskSize == size && _maskRefl == refl)
        return _reflectionMask;
    if (_reflectionMask) { CGImageRelease(_reflectionMask); _reflectionMask = NULL; }
    _maskSize = size; _maskRefl = refl;

    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size, (size_t)refl,
                                             8, (size_t)size, gray, kCGImageAlphaNone);
    if (ctx) {
        CGFloat top[2] = {0.55f, 1.0f};
        CGFloat bot[2] = {0.00f, 1.0f};
        CGColorRef cTop = CGColorCreate(gray, top);
        CGColorRef cBot = CGColorCreate(gray, bot);
        CGColorRef colors[2] = {cTop, cBot};
        CFArrayRef arr = CFArrayCreate(NULL, (const void **)colors, 2,
                                       &kCFTypeArrayCallBacks);
        CGFloat locs[2] = {0.0f, 1.0f};
        CGGradientRef grad = CGGradientCreateWithColors(gray, arr, locs);
        if (grad) {
            CGContextDrawLinearGradient(ctx, grad,
                CGPointMake(0, (CGFloat)refl), CGPointMake(0, 0), 0);
            CGGradientRelease(grad);
        }
        CFRelease(arr);
        CGColorRelease(cTop); CGColorRelease(cBot);
        _reflectionMask = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
    }
    CGColorSpaceRelease(gray);
    return _reflectionMask;
}

- (NSString *)cacheKeyForItem:(IPCMediaItem *)item size:(NSInteger)size {
    return [NSString stringWithFormat:@"%llu-%d-%d",
            (unsigned long long)item.persistentID, (int)size, _big ? 1 : 0];
}

- (UIImage *)cachedCompositeForItem:(IPCMediaItem *)item size:(NSInteger)size {
    NSString *key = [self cacheKeyForItem:item size:size];
    UIImage *img = [_imageCache objectForKey:key];
    if (img) {
        [_cacheOrder removeObject:key];
        [_cacheOrder addObject:key];
        return img;
    }

    NSInteger refl = (NSInteger)floorf((CGFloat)size * 0.25f);
    CGImageRef mask = [self reflectionMaskForSize:size refl:refl];
    CGImageRef src = [item artworkWithSize:CGSizeMake((CGFloat)size, (CGFloat)size)].CGImage;
    if (!src) src = [self defaultImageForSize:size];
    if (!src) return nil;

    NSInteger totalH = size + refl + 1;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size, (size_t)totalH,
        8, (size_t)size * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CGColorSpaceRelease(cs); return nil; }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);

    // Cover at the top (CoreGraphics origin is bottom-left).
    CGContextDrawImage(ctx, CGRectMake(0, (CGFloat)(refl + 1), (CGFloat)size, (CGFloat)size), src);

    // Mirrored bottom slice with a pre-built alpha gradient (no runtime mask).
    CGRect rr = CGRectMake(0, 0, (CGFloat)size, (CGFloat)refl);
    if (mask) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, rr);
        CGContextClipToMask(ctx, rr, mask);
        CGContextTranslateCTM(ctx, 0, (CGFloat)refl);
        CGContextScaleCTM(ctx, 1.0f, -1.0f);
        CGContextDrawImage(ctx,
            CGRectMake(0, -(CGFloat)(size - refl), (CGFloat)size, (CGFloat)size), src);
        CGContextRestoreGState(ctx);
    }

    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    if (!out) return nil;
    UIImage *result = [UIImage imageWithCGImage:out];
    CGImageRelease(out);

    [_imageCache setObject:result forKey:key];
    [_cacheOrder addObject:key];
    while ([_cacheOrder count] > [IPCDeviceProfile current].metrics.coverFlowCacheLimit) {
        NSString *old = [[_cacheOrder objectAtIndex:0] retain];
        [_cacheOrder removeObjectAtIndex:0];
        [_imageCache removeObjectForKey:old];
        [old release];
    }
    return result;
}

- (CGImageRef)defaultImageForSize:(NSInteger)size {
    // A neutral placeholder; the app prefers the theme default cover.
    UIGraphicsBeginImageContext(CGSizeMake((CGFloat)size, (CGFloat)size));
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [IPCClassicTheme rgb:40 g:44 b:50].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, size, size));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img.CGImage;
}

- (CGImageRef)newReflectionMaskForSize:(NSInteger)size refl:(NSInteger)refl {
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size, (size_t)refl,
                                             8, (size_t)size, gray, kCGImageAlphaNone);
    CGImageRef mask = NULL;
    if (ctx) {
        CGFloat top[2] = {0.55f, 1.0f};
        CGFloat bot[2] = {0.00f, 1.0f};
        CGColorRef cTop = CGColorCreate(gray, top);
        CGColorRef cBot = CGColorCreate(gray, bot);
        CGColorRef colors[2] = {cTop, cBot};
        CFArrayRef arr = CFArrayCreate(NULL, (const void **)colors, 2, &kCFTypeArrayCallBacks);
        CGFloat locs[2] = {0.0f, 1.0f};
        CGGradientRef grad = CGGradientCreateWithColors(gray, arr, locs);
        if (grad) {
            CGContextDrawLinearGradient(ctx, grad,
                CGPointMake(0, (CGFloat)refl), CGPointMake(0, 0), 0);
            CGGradientRelease(grad);
        }
        CFRelease(arr);
        CGColorRelease(cTop); CGColorRelease(cBot);
        mask = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
    }
    CGColorSpaceRelease(gray);
    return mask; // retained
}

- (CGImageRef)createCompositeFromImage:(CGImageRef)src
                                  size:(NSInteger)size
                                  refl:(NSInteger)refl
                                  mask:(CGImageRef)mask {
    if (!src) return NULL;
    NSInteger totalH = size + refl + 1;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size, (size_t)totalH,
        8, (size_t)size * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CGColorSpaceRelease(cs); return NULL; }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, (CGFloat)(refl + 1), (CGFloat)size, (CGFloat)size), src);
    CGRect rr = CGRectMake(0, 0, (CGFloat)size, (CGFloat)refl);
    if (mask) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, rr);
        CGContextClipToMask(ctx, rr, mask);
        CGContextTranslateCTM(ctx, 0, (CGFloat)refl);
        CGContextScaleCTM(ctx, 1.0f, -1.0f);
        CGContextDrawImage(ctx,
            CGRectMake(0, -(CGFloat)(size - refl), (CGFloat)size, (CGFloat)size), src);
        CGContextRestoreGState(ctx);
    }
    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    return out; // retained
}

- (CGImageRef)grayImageForSize:(NSInteger)size {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)size, (size_t)size,
        8, (size_t)size * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CGColorSpaceRelease(cs); return NULL; }
    CGContextSetFillColorWithColor(ctx, [IPCClassicTheme rgb:40 g:44 b:50].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, size, size));
    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    return out;
}

- (UIImage *)makePlaceholderForSize:(NSInteger)size {
    NSInteger refl = (NSInteger)floorf((CGFloat)size * 0.25f);
    CGImageRef mask = [self newReflectionMaskForSize:size refl:refl];
    UIImage *art = [[IPCThemeManager current] imageNamed:@"default_album_cover"];
    CGImageRef src = art.CGImage;
    if (!src) src = [self grayImageForSize:size];
    CGImageRef comp = [self createCompositeFromImage:src size:size refl:refl mask:mask];
    if (src && src != art.CGImage) CGImageRelease(src);
    CGImageRelease(mask);
    if (!comp) return nil;
    UIImage *out = [UIImage imageWithCGImage:comp];
    CGImageRelease(comp);
    return out;
}

- (UIImage *)imageForIndex:(NSInteger)index size:(NSInteger)size {
    if (index < 0 || index >= (NSInteger)[_items count]) return nil;
    NSString *key = [self cacheKeyForItem:[_items objectAtIndex:index] size:size];
    UIImage *img = [_imageCache objectForKey:key];
    if (img) {
        [_cacheOrder removeObject:key];
        [_cacheOrder addObject:key];
        return img;
    }
    if (!_placeholder || _placeholderSize != size) {
        [_placeholder release];
        _placeholder = [[self makePlaceholderForSize:size] retain];
        _placeholderSize = size;
    }
    [self requestDecodeForIndex:index size:size];
    return _placeholder;
}

- (void)requestDecodeForIndex:(NSInteger)index size:(NSInteger)size {
    NSNumber *key = [NSNumber numberWithInteger:index];
    if ([_pendingDecodes containsObject:key]) return;
    if (fabsf(_vel) > 9.0f && labs((long)(index - _targetIndex)) > 3) return;
    [_pendingDecodes addObject:key];
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        key, @"index", [NSNumber numberWithInteger:size], @"size", nil];
    NSInvocationOperation *op = [[NSInvocationOperation alloc]
        initWithTarget:self selector:@selector(decodeOnBackground:) object:info];
    [_decodeQueue addOperation:op];
    [op release];
}

- (void)clearPendingDecode:(NSNumber *)key {
    [_pendingDecodes removeObject:key];
}

- (void)decodeOnBackground:(NSDictionary *)info {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNumber *key = [info objectForKey:@"index"];
    NSInteger index = [key integerValue];
    NSInteger size = [[info objectForKey:@"size"] integerValue];

    if (labs((long)(index - _targetIndex)) > 5) {
        [self performSelectorOnMainThread:@selector(clearPendingDecode:)
                               withObject:key waitUntilDone:NO];
        [pool drain];
        return;
    }

    IPCMediaItem *item = [_items objectAtIndex:index];
    UIImage *art = [item artworkWithSize:CGSizeMake((CGFloat)size, (CGFloat)size)];
    CGImageRef src = art.CGImage;
    if (!src) src = [self grayImageForSize:size];
    NSInteger refl = (NSInteger)floorf((CGFloat)size * 0.25f);
    CGImageRef mask = [self newReflectionMaskForSize:size refl:refl];
    CGImageRef comp = [self createCompositeFromImage:src size:size refl:refl mask:mask];
    if (src && src != art.CGImage) CGImageRelease(src);
    CGImageRelease(mask);

    if (comp) {
        UIImage *out = [UIImage imageWithCGImage:comp];
        CGImageRelease(comp);
        NSDictionary *payload = [NSDictionary dictionaryWithObjectsAndKeys:
            key, @"index", out, @"image", nil];
        [self performSelectorOnMainThread:@selector(finishDecode:)
                               withObject:payload waitUntilDone:NO];
    } else {
        [self performSelectorOnMainThread:@selector(clearPendingDecode:)
                               withObject:key waitUntilDone:NO];
    }
    [pool drain];
}

- (void)finishDecode:(NSDictionary *)payload {
    NSNumber *key = [payload objectForKey:@"index"];
    NSInteger index = [key integerValue];
    UIImage *img = [payload objectForKey:@"image"];
    [_pendingDecodes removeObject:key];
    if (!img) return;

    IPCMediaItem *item = [_items objectAtIndex:index];
    NSString *ck = [self cacheKeyForItem:item size:(NSInteger)img.size.width];
    [_imageCache setObject:img forKey:ck];
    [_cacheOrder addObject:ck];
    while ([_cacheOrder count] > [IPCDeviceProfile current].metrics.coverFlowCacheLimit) {
        NSString *old = [[_cacheOrder objectAtIndex:0] retain];
        [_cacheOrder removeObjectAtIndex:0];
        [_imageCache removeObjectForKey:old];
        [old release];
    }

    NSInteger slot = ((index % 9) + 9) % 9;
    if (_slotIndex[slot] == index && !_slots[slot].hidden) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _slots[slot].contents = (id)img.CGImage;
        [CATransaction commit];
    }
}

- (void)updateCentered {
    NSInteger n = (NSInteger)[_items count];
    if (n <= 0) {
        _titleLabel.text = @"";
        _artistLabel.text = @"";
        return;
    }
    NSInteger centered = (NSInteger)floorf((float)_pos + 0.5f);
    if (centered < 0) centered = 0;
    if (centered >= n) centered = n - 1;
    if (centered == _lastCentered) return;

    CFTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (fabsf(_vel) >= 6.0f && (now - _lastCaptionTime) < 0.12) return;

    _lastCentered = centered;
    _lastCaptionTime = now;
    IPCMediaItem *item = [_items objectAtIndex:centered];
    _titleLabel.text = [item album] ? [item album] : [item displayTitle];
    _artistLabel.text = [item displayArtist];

    if (!_suppressTick && now - _lastTickTime >= 0.065) {
        _lastTickTime = now;
        [[IPCFeedback shared] playTick];
    }
    if ([_delegate respondsToSelector:@selector(coverFlowView:centeredOnIndex:)])
        [_delegate coverFlowView:self centeredOnIndex:centered];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _titleLabel.frame = CGRectMake(10, h - 56, w - 20, 18);
    _artistLabel.frame = CGRectMake(10, h - 40, w - 20, 14);
    [self layoutForPosition:_pos];
}

- (void)layoutForPosition:(CGFloat)pos {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    NSInteger n = (NSInteger)[_items count];
    if (n <= 0 || w < 1.0f || h < 1.0f) {
        NSInteger s;
        for (s = 0; s < 9; s++) _slots[s].hidden = YES;
        return;
    }
    CGFloat size = MIN(w * (_big ? 0.54f : 0.34f), h / 1.3f);
    if (size < 1.0f) size = 1.0f;
    NSInteger sizeI = (NSInteger)size;
    CGFloat refl = floorf(size * 0.25f);
    CGFloat totalH = size + refl + 1.0f;
    CGFloat centerY = h * 0.5f;
    CGFloat persp = -0.35f / size;
    NSInteger centerIdx = (NSInteger)floorf((float)pos + 0.5f);
    _coverSize = sizeI;
    _reflSize = (NSInteger)refl;

    BOOL slotUsed[9] = {NO, NO, NO, NO, NO, NO, NO, NO, NO};
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSInteger idx;
    for (idx = centerIdx - 4; idx <= centerIdx + 4; idx++) {
        if (idx < 0 || idx >= n) continue;
        NSInteger slot = ((idx % 9) + 9) % 9;
        slotUsed[slot] = YES;
        CALayer *layer = _slots[slot];
        layer.hidden = NO;

        if (_slotIndex[slot] != idx) {
            _slotIndex[slot] = idx;
            UIImage *img = [self imageForIndex:idx size:sizeI];
            layer.contents = (id)img.CGImage;
        }

        CGFloat d = (CGFloat)idx - pos;
        CGFloat ad = fabsf(d);
        CGFloat c1 = MIN(ad, 1.0f);
        CGFloat c2 = MAX(0.0f, MIN(ad - 1.0f, 3.0f));
        CGFloat off = (d < 0.0f ? -1.0f : 1.0f) * w * (0.25f * c1 + 0.085f * c2);
        CGFloat sc = 1.0f - 0.22f * c1;
        CGFloat alpha = IPCClamp(4.0f - ad, 0.0f, 1.0f);
        CGFloat angle = IPCClamp(d, -1.0f, 1.0f);

        CATransform3D t = CATransform3DIdentity;
        t.m34 = persp;
        t = CATransform3DRotate(t, -angle * 0.95f, 0.0f, 1.0f, 0.0f);
        t = CATransform3DScale(t, sc, sc, 1.0f);

        layer.bounds = CGRectMake(0, 0, size, totalH);
        layer.position = CGPointMake(w * 0.5f + off, centerY);
        layer.zPosition = -ad * 10.0f;
        layer.opacity = alpha;
        layer.transform = t;
    }
    NSInteger s;
    for (s = 0; s < 9; s++) {
        if (!slotUsed[s]) {
            _slots[s].hidden = YES;
            _slotIndex[s] = -1;
        }
    }
    [CATransaction commit];
}

@end
