#import "LDQrScanViewController.h"
@import AVFoundation;
#import "linkdesk_qr_contract.h"

static NSString *LDQRText(NSString *zh, NSString *en) {
    return [[NSLocale.preferredLanguages.firstObject lowercaseString] hasPrefix:@"zh"] ? zh : en;
}
static int64_t LDWallMs(void) { return (int64_t)(NSDate.date.timeIntervalSince1970 * 1000); }
static int64_t LDUptimeMs(void) { return (int64_t)(NSProcessInfo.processInfo.systemUptime * 1000); }

static UILabel *LDQRLabel(NSString *text, UIFontTextStyle style, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:style];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

@interface LDQrScanViewController () <AVCaptureMetadataOutputObjectsDelegate>
- (void)cameraPermission:(BOOL)granted token:(NSUInteger)token;
- (void)attachSession:(AVCaptureSession *)session output:(AVCaptureMetadataOutput *)output token:(NSUInteger)token;
- (void)scanTimedOut:(NSUInteger)token;
- (void)stopCamera;
- (void)clearNotice;
- (void)refreshNotice;
@end
@implementation LDQrScanViewController {
    AVCaptureSession *_session; // Ownership changes on main; start/stop run on the serial capture queue.
    dispatch_queue_t _captureQueue;
    AVCaptureVideoPreviewLayer *_previewLayer;
    UIView *_preview;
    UILabel *_status, *_countdown;
    UIButton *_start, *_cancel;
    NSTimer *_scanTimeout, *_noticeTimer;
    NSUInteger _generation;
    BOOL _loading, _accepting;
    struct ldqr_notice _notice; // Timestamps only. Cleared with the view; never a pending host.
}

+ (AVCaptureDevice *)rearCamera {
    return [AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera
                                               mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionBack];
}
+ (BOOL)hasCamera { return [self rearCamera] != nil; }

- (void)viewDidLoad {
    [super viewDidLoad];
    _captureQueue = dispatch_queue_create("local.linkdesk.camera", DISPATCH_QUEUE_SERIAL);
    self.modalInPresentation = YES;
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    UIStackView *column = [UIStackView new];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 12;
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:column];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [column.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:24],
        [column.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:24],
        [column.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-24],
        [column.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [column.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-48],
    ]];
    UILabel *title = LDQRLabel(LDQRText(@"扫描电脑邀请", @"Scan a computer invitation"), UIFontTextStyleTitle2, UIColor.labelColor);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    [column addArrangedSubview:title];
    _status = LDQRLabel(LDQRText(@"请准备好电脑上的邀请二维码。点击后才会开启相机。", @"Have the invitation QR ready. The camera opens only when you tap Start."),
                        UIFontTextStyleBody, UIColor.secondaryLabelColor);
    [column addArrangedSubview:_status];
    _preview = [UIView new]; _preview.backgroundColor = UIColor.blackColor;
    _preview.hidden = YES;
    NSLayoutConstraint *previewHeight = [_preview.heightAnchor constraintEqualToConstant:220];
    previewHeight.priority = UILayoutPriorityRequired - 1;
    previewHeight.active = YES;
    _preview.layer.cornerRadius = 12; _preview.clipsToBounds = YES;
    [column addArrangedSubview:_preview];
    _countdown = LDQRLabel(@"", UIFontTextStyleCallout, UIColor.secondaryLabelColor);
    _countdown.hidden = YES;
    [column addArrangedSubview:_countdown];
    _start = [UIButton buttonWithType:UIButtonTypeSystem];
    [_start setTitle:LDQRText(@"开始扫描", @"Start scanning") forState:UIControlStateNormal];
    [_start addTarget:self action:@selector(startTapped) forControlEvents:UIControlEventTouchUpInside];
    [_start.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [column addArrangedSubview:_start];
    _cancel = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancel setTitle:LDQRText(@"取消", @"Cancel") forState:UIControlStateNormal];
    [_cancel addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [_cancel.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [column addArrangedSubview:_cancel];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(didEnterBackground:)
                                               name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(captureFailed:)
                                               name:AVCaptureSessionRuntimeErrorNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(captureFailed:)
                                               name:AVCaptureSessionWasInterruptedNotification object:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _previewLayer.frame = _preview.bounds;
    if (_previewLayer.connection.isVideoOrientationSupported) {
        switch (self.view.window.windowScene.interfaceOrientation) {
            case UIInterfaceOrientationLandscapeLeft: _previewLayer.connection.videoOrientation = AVCaptureVideoOrientationLandscapeLeft; break;
            case UIInterfaceOrientationLandscapeRight: _previewLayer.connection.videoOrientation = AVCaptureVideoOrientationLandscapeRight; break;
            case UIInterfaceOrientationPortraitUpsideDown: _previewLayer.connection.videoOrientation = AVCaptureVideoOrientationPortraitUpsideDown; break;
            default: _previewLayer.connection.videoOrientation = AVCaptureVideoOrientationPortrait; break;
        }
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopCamera];
    [self clearNotice];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)clearNotice {
    [_noticeTimer invalidate]; _noticeTimer = nil;
    _notice = (struct ldqr_notice){0};
    _countdown.text = nil; _countdown.hidden = YES;
}

- (void)stopCamera {
    ++_generation;
    _loading = NO; _accepting = NO;
    [_scanTimeout invalidate]; _scanTimeout = nil;
    AVCaptureSession *session = _session; _session = nil;
    [_previewLayer removeFromSuperlayer]; _previewLayer = nil;
    _preview.hidden = YES;
    if (session) dispatch_async(_captureQueue, ^{ [session stopRunning]; });
}

- (void)close {
    [self stopCamera];
    [self clearNotice];
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)didEnterBackground:(NSNotification *)event {
    (void)event;
    [self close]; // No camera or notice survives background suspension; never restarts automatically.
}
- (void)captureFailed:(NSNotification *)event {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_session && event.object == self->_session) {
            [self stopCamera];
            [self setStatus:LDQRText(@"相机不可用，请重试。", @"Camera unavailable. Try again.")];
        }
    });
}
- (void)setStatus:(NSString *)message {
    _status.text = message;
    _start.enabled = YES;
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _status);
}
- (void)startTapped {
    if (_loading || _accepting || _notice.expires_at != 0) return;
    _loading = YES;
    _start.enabled = NO;
    NSUInteger token = ++_generation;
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (status == AVAuthorizationStatusNotDetermined) {
        __weak typeof(self) weak = self;
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{ [weak cameraPermission:granted token:token]; });
        }];
    } else {
        [self cameraPermission:(status == AVAuthorizationStatusAuthorized) token:token];
    }
}

- (void)cameraPermission:(BOOL)granted token:(NSUInteger)token {
    if (token != _generation || !_loading) return;
    if (!granted) {
        [self stopCamera];
        [self setStatus:LDQRText(@"未获得相机权限。未执行扫描。", @"Camera permission was not granted. No scan was made.")];
        return;
    }
    __weak typeof(self) weak = self;
    dispatch_async(_captureQueue, ^{
        AVCaptureDevice *device = [LDQrScanViewController rearCamera];
        AVCaptureSession *session = [AVCaptureSession new];
        AVCaptureDeviceInput *input = device ? [AVCaptureDeviceInput deviceInputWithDevice:device error:NULL] : nil;
        AVCaptureMetadataOutput *output = [AVCaptureMetadataOutput new];
        if (input && [session canAddInput:input]) {
            [session addInput:input];
            if ([session canSetSessionPreset:AVCaptureSessionPreset1280x720]) session.sessionPreset = AVCaptureSessionPreset1280x720;
            if ([session canAddOutput:output]) {
                [session addOutput:output];
                if ([output.availableMetadataObjectTypes containsObject:AVMetadataObjectTypeQRCode]) {
                    output.metadataObjectTypes = @[AVMetadataObjectTypeQRCode];
                    dispatch_async(dispatch_get_main_queue(), ^{ [weak attachSession:session output:output token:token]; });
                    return;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ [weak attachSession:nil output:nil token:token]; });
    });
}

- (void)attachSession:(AVCaptureSession *)session output:(AVCaptureMetadataOutput *)output token:(NSUInteger)token {
    if (!_loading || token != _generation || !self.view.window) return;
    _loading = NO;
    if (!session) {
        [self setStatus:LDQRText(@"没有可用的扫码相机。", @"A compatible camera is unavailable.")];
        return;
    }
    _session = session;
    _accepting = YES;
    _preview.hidden = NO;
    _previewLayer = [AVCaptureVideoPreviewLayer layerWithSession:session];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    [_preview.layer addSublayer:_previewLayer];
    [self.view setNeedsLayout];
    [output setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];
    _status.text = LDQRText(@"将完整二维码放入取景框。45 秒后停止扫描。", @"Keep the complete QR in view. Scanning stops after 45 seconds.");
    __weak typeof(self) weak = self;
    _scanTimeout = [NSTimer timerWithTimeInterval:45 repeats:NO block:^(NSTimer *timer) {
        (void)timer;
        [weak scanTimedOut:token];
    }];
    [NSRunLoop.mainRunLoop addTimer:_scanTimeout forMode:NSRunLoopCommonModes];
    dispatch_async(_captureQueue, ^{ [session startRunning]; });
}

- (void)scanTimedOut:(NSUInteger)token {
    if (token != _generation) return;
    [self stopCamera];
    [self setStatus:LDQRText(@"扫描已超时，可重新开始。", @"Scan timed out. You can try again.")];
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)objects
       fromConnection:(AVCaptureConnection *)connection {
    (void)connection;
    if (!_accepting || [_session.outputs indexOfObjectIdenticalTo:output] == NSNotFound) return;
    for (AVMetadataObject *object in objects) {
        if (![object.type isEqualToString:AVMetadataObjectTypeQRCode] ||
            ![object isKindOfClass:AVMetadataMachineReadableCodeObject.class]) continue;
        NSString *code = ((AVMetadataMachineReadableCodeObject *)object).stringValue;
        // Bound the conversion, preserve exact bytes and never expose the decoded payload.
        NSData *bytes = code.length == 124 ? [code dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO] : nil;
        [self stopCamera];
        enum ldqr_status verdict = ldqr_make_notice(bytes.bytes, bytes.length, LDWallMs(), LDUptimeMs(), &_notice);
        if (verdict != LDQR_VALID) {
            [self setStatus:verdict == LDQR_EXPIRED ? LDQRText(@"邀请已过期，请在电脑上生成新码。", @"Invitation expired. Generate a new code on your computer.") :
             verdict == LDQR_TOO_FAR_IN_FUTURE || verdict == LDQR_INVALID_CLOCK ? LDQRText(@"邀请时间无效，请检查两端时钟。", @"Invalid invitation lifetime. Check the clocks on both devices.") :
             LDQRText(@"不是有效的轻连邀请。未打开链接或添加设备。", @"Not a LinkDesk invitation. No link was opened and no device was added.")];
            return;
        }
        _status.text = LDQRText(@"已扫码 · 未获授权\n此版本未向电脑发送授权请求，也没有添加设备。",
                                @"Invitation scanned · Not authorized\nNo approval request was sent, and no computer was added.");
        _start.hidden = YES; _countdown.hidden = NO;
        [_cancel setTitle:LDQRText(@"移除邀请", @"Dismiss invitation") forState:UIControlStateNormal];
        __weak typeof(self) weak = self;
        _noticeTimer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            (void)timer; [weak refreshNotice];
        }];
        [NSRunLoop.mainRunLoop addTimer:_noticeTimer forMode:NSRunLoopCommonModes];
        [self refreshNotice];
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _status);
        return;
    }
}

- (void)refreshNotice {
    int64_t left = ldqr_notice_remaining(&_notice, LDWallMs(), LDUptimeMs());
    if (left == 0) {
        [self clearNotice];
        [self close];
        return;
    }
    _countdown.text = [NSString stringWithFormat:LDQRText(@"邀请剩余 %lld 秒", @"Expires in %lld s"), (long long)left];
}
@end
