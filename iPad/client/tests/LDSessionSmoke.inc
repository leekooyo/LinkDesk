/* Compiled into the simulator Debug build only. Exercise the session controls
 * over a blank canvas, recording keyboard shortcuts without opening a stream. */
@interface StreamFrameViewController (LDSmokeEntry)
- (void)ldInstallControls;
@end

@interface StreamView (LDInputSmoke)
- (void)ldFlushCommittedText;
@end

@interface LDSmokeStream : StreamView
@property (nonatomic, strong) NSMutableArray<NSNumber *> *keyEvents;
@property (nonatomic, strong) NSMutableArray<NSString *> *sentText;
@end

@implementation LDSmokeStream
- (void)ldTransmitText:(NSString *)text { [self.sentText addObject:text]; }
- (void)ldTransmitKey:(short)key down:(BOOL)down flags:(unsigned char)flags {
    [self.keyEvents addObject:@(down ? key : -key)];
}
@end

@interface LDSessionSmoke : StreamFrameViewController
@property (nonatomic, strong) LDSmokeStream *canvas;
@end

@implementation LDSessionSmoke
- (void)viewDidLoad {
    self.view.backgroundColor = [UIColor colorWithRed:0.18 green:0.24 blue:0.29 alpha:1];
    self.streamConfig = [StreamConfiguration new];
    self.streamConfig.linkDeskRoute = @"局域网";
    self.streamConfig.width = 1920;
    self.streamConfig.height = 1080;
    self.canvas = [[LDSmokeStream alloc] initWithFrame:self.view.bounds];
    self.canvas.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.canvas.keyEvents = [NSMutableArray new];
    self.canvas.sentText = [NSMutableArray new];
    [self.view addSubview:self.canvas];
    [self.canvas setupStreamView:nil interactionDelegate:self config:self.streamConfig];
    [self setValue:self.canvas forKey:@"streamView"];
    [self ldInstallControls];
}
- (UIView *)find:(NSString *)identifier in:(UIView *)view {
    if (view.hidden || view.alpha < 0.01) return nil;
    if ([view.accessibilityIdentifier isEqual:identifier]) return view;
    for (UIView *child in view.subviews) {
        UIView *match = [self find:identifier in:child];
        if (match) return match;
    }
    return nil;
}
- (void)tap:(NSString *)identifier {
    [self.view layoutIfNeeded];
    UIView *item = [self find:identifier in:self.view];
    if ([item isKindOfClass:UIControl.class]) {
        [(UIControl *)item sendActionsForControlEvents:UIControlEventTouchUpInside];
    } else if ([item isKindOfClass:UICollectionViewCell.class]) {
        UIView *ancestor = item.superview;
        while (ancestor && ![ancestor isKindOfClass:UICollectionView.class]) ancestor = ancestor.superview;
        UICollectionView *grid = (UICollectionView *)ancestor;
        NSIndexPath *path = [grid indexPathForCell:(UICollectionViewCell *)item];
        if (!path) [NSException raise:@"LDSessionSmoke" format:@"Invisible cell: %@",identifier];
        [grid.delegate collectionView:grid didSelectItemAtIndexPath:path];
    } else {
        [NSException raise:@"LDSessionSmoke" format:@"Control unavailable: %@",identifier];
    }
    [self.view layoutIfNeeded];
}
- (NSString *)output:(NSString *)name {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:name];
}
- (void)capture:(NSString *)name {
    [self.view layoutIfNeeded];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:self.view.bounds];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [self.view drawViewHierarchyInRect:self.view.bounds afterScreenUpdates:YES];
    }];
    [UIImagePNGRepresentation(image) writeToFile:[self output:name] atomically:YES];
}
- (void)check:(BOOL)passed message:(NSString *)message {
    if (!passed) [NSException raise:@"LDSessionSmoke" format:@"%@",message];
}
- (void)exercise {
    @try {
        [self capture:@"iPad-session.png"];
        [self tap:@"ld.rail.desktop"];
        [self check:[self.canvas.keyEvents isEqual:@[@0x5B,@0x44,@(-0x44),@(-0x5B)]] message:@"Win+D"];
        [self.canvas.keyEvents removeAllObjects];
        [self tap:@"ld.rail.windows"];
        [self check:[self.canvas.keyEvents isEqual:@[@0x5B,@0x09,@(-0x09),@(-0x5B)]] message:@"Win+Tab"];
        [self tap:@"ld.rail.operations"];
        [self check:[self find:@"ld.drawer" in:self.view] != nil message:@"open drawer"];
        [self tap:@"ld.rail.keyboard"];
        [self check:[self find:@"ld.drawer" in:self.view] == nil message:@"drawer and keyboard overlap"];
        UITextField *ime = nil;
        for (UIView *view in self.canvas.subviews) {
            if ([view isKindOfClass:UITextField.class]) ime = (UITextField *)view;
        }
        [self check:ime.isFirstResponder message:@"system input focus"];
        [ime setMarkedText:@"ni" selectedRange:NSMakeRange(2,0)];
        [self.canvas ldFlushCommittedText];
        [self check:self.canvas.sentText.count == 0 message:@"candidate sent before commit"];
        [self tap:@"ld.keyboard.tab.shortcuts"];
        [self check:self.canvas.sentText.count == 0 message:@"switch committed unfinished input"];
        [self tap:@"ld.keyboard.tab.ime"];
        [ime setMarkedText:@"你好" selectedRange:NSMakeRange(2,0)];
        [ime unmarkText];
        [self.canvas ldFlushCommittedText];
        [self.canvas ldFlushCommittedText];
        [self check:[self.canvas.sentText isEqual:@[@"你好"]] message:@"Chinese commit count"];
        [self tap:@"ld.keyboard.tab.shortcuts"];
        [self.canvas.keyEvents removeAllObjects];
        [self tap:@"ld.keyboard.shortcut.Ctrl+C"];
        [self check:[self.canvas.keyEvents isEqual:@[@0xA2,@0x43,@(-0x43),@(-0xA2)]] message:@"Ctrl+C"];
        [self capture:@"iPad-shortcuts.png"];
        [self tap:@"ld.keyboard.tab.pc"];
        [self capture:@"iPad-keyboard.png"];
        [self.canvas.keyEvents removeAllObjects];
        [self tap:@"ld.keyboard.pc.combo"];
        [self tap:@"ld.keyboard.key.Ctrl"];
        [self check:self.canvas.keyEvents.count == 0 message:@"latched modifier sent before target"];
        [self tap:@"ld.keyboard.key.A"];
        [self check:[self.canvas.keyEvents isEqual:@[@0xA2,@0x41,@(-0x41),@(-0xA2)]] message:@"latched Ctrl+A"];
        [self tap:@"ld.keyboard.pc.page"];
        [self check:[self find:@"ld.keyboard.key.F12" in:self.view] != nil message:@"second PC page"];
        [self tap:@"ld.keyboard.close"];
        [self check:[self find:@"ld.rail.keyboard" in:self.view] != nil message:@"restore rail"];
        [@"PASS" writeToFile:[self output:@"ld-session-test.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    } @catch (NSException *error) {
        [error.reason writeToFile:[self output:@"ld-session-test.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}
@end

static void LDRunSessionSmoke(UIViewController *home) {
    LDSessionSmoke *fixture = [LDSessionSmoke new];
    fixture.modalPresentationStyle = UIModalPresentationFullScreen;
    [home presentViewController:fixture animated:NO completion:^{
        dispatch_async(dispatch_get_main_queue(), ^{ [fixture exercise]; });
    }];
}
