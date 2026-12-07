// Methods included inside StreamFrameViewController's iOS implementation.
// LinkDesk iPad additions. GPL-3.0-or-later.
- (UIButton *)ldRailButton:(NSString *)title symbol:(NSString *)symbol identifier:(NSString *)identifier
                    action:(void (^)(void))action {
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.image = [UIImage systemImageNamed:symbol];
    config.imagePlacement = NSDirectionalRectEdgeTop;
    config.imagePadding = 6;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.baseForegroundColor = UIColor.whiteColor;
    config.contentInsets = NSDirectionalEdgeInsetsMake(4, 2, 4, 2);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightMedium]
    }];
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.accessibilityIdentifier = identifier;
    button.accessibilityLabel = title;
    button.titleLabel.numberOfLines = 2;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *sender) { action(); }]
      forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)ldInstallControls {
    if (!self.streamConfig.linkDeskRoute || _ldRail) return;
    __weak StreamFrameViewController *weak = self;
    _ldKeyboardPanel = [[LDKeyboardPanel alloc] initWithStreamView:_streamView presenter:self];
    _ldKeyboardPanel.visibilityChanged = ^(BOOL visible) { [weak ldKeyboardVisibility:visible]; };
    _ldRail = [UIStackView new];
    _ldRail.axis = UILayoutConstraintAxisVertical;
    _ldRail.distribution = UIStackViewDistributionFillEqually;
    _ldRail.backgroundColor = [UIColor colorWithWhite:0.055 alpha:0.90];
    _ldRail.translatesAutoresizingMaskIntoConstraints = NO;
    _ldRail.accessibilityIdentifier = @"ld.rail";
    [_ldRail addArrangedSubview:[self ldRailButton:@"操作" symbol:@"slider.horizontal.3" identifier:@"ld.rail.operations" action:^{
        [weak ldTogglePanel];
    }]];
    [_ldRail addArrangedSubview:[self ldRailButton:@"键盘" symbol:@"keyboard" identifier:@"ld.rail.keyboard" action:^{
        [weak ldShowKeyboard];
    }]];
    [_ldRail addArrangedSubview:[self ldRailButton:@"显示桌面" symbol:@"macwindow" identifier:@"ld.rail.desktop" action:^{
        [weak ldWindowsKey:0x44];
    }]];
    [_ldRail addArrangedSubview:[self ldRailButton:@"展示所有窗口" symbol:@"rectangle.stack" identifier:@"ld.rail.windows" action:^{
        [weak ldWindowsKey:0x09];
    }]];
    _ldTab = [self ldRailButton:@"展开" symbol:@"chevron.left" identifier:@"ld.rail.expand" action:^{
        [weak ldSetRailHidden:NO];
    }];
    _ldTab.backgroundColor = _ldRail.backgroundColor;
    _ldTab.layer.cornerRadius = 8;
    _ldTab.translatesAutoresizingMaskIntoConstraints = NO;
    _ldPanel = [UIView new];
    _ldPanel.backgroundColor = [UIColor colorWithWhite:0.13 alpha:0.97];
    _ldPanel.layer.cornerRadius = 14;
    _ldPanel.translatesAutoresizingMaskIntoConstraints = NO;
    _ldPanel.accessibilityIdentifier = @"ld.drawer";
    [self.view addSubview:_ldPanel];
    [self.view addSubview:_ldRail];
    [self.view addSubview:_ldTab];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *drawerWidth = [_ldPanel.widthAnchor constraintEqualToConstant:320];
    drawerWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [_ldRail.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_ldRail.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_ldRail.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_ldRail.widthAnchor constraintEqualToConstant:72],
        [_ldTab.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_ldTab.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
        [_ldTab.widthAnchor constraintEqualToConstant:44], [_ldTab.heightAnchor constraintEqualToConstant:56],
        [_ldPanel.trailingAnchor constraintEqualToAnchor:_ldRail.leadingAnchor constant:-4],
        [_ldPanel.topAnchor constraintEqualToAnchor:safe.topAnchor constant:4],
        [_ldPanel.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-4],
        [_ldPanel.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:4],
        drawerWidth
    ]];
    _ldStack = LDColumn(_ldPanel,14);
    _ldPanel.hidden = YES;
    [self ldKeyboardVisibility:NO];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(ldKeyboardRequest:) name:LDSessionToggleKeyboardNotification object:_streamView];
    [center addObserver:self selector:@selector(ldRefreshPeripherals:) name:LDSessionPointerObservedNotification object:_streamView];
    for (NSNotificationName name in @[GCKeyboardDidConnectNotification, GCKeyboardDidDisconnectNotification,
                                      GCMouseDidConnectNotification, GCMouseDidDisconnectNotification,
                                      GCControllerDidConnectNotification, GCControllerDidDisconnectNotification]) {
        [center addObserver:self selector:@selector(ldRefreshPeripherals:) name:name object:nil];
    }
}
- (void)ldKeyboardVisibility:(BOOL)visible {
    BOOL collapsed = [NSUserDefaults.standardUserDefaults boolForKey:@"ld.railHidden"];
    _ldRail.hidden = visible || collapsed;
    _ldTab.hidden = visible || !collapsed;
    if (visible || collapsed) _ldPanel.hidden = YES;
}
- (void)ldSetRailHidden:(BOOL)hidden {
    [NSUserDefaults.standardUserDefaults setBool:hidden forKey:@"ld.railHidden"];
    [self ldKeyboardVisibility:NO];
}
- (void)ldShowKeyboard {
    _ldPanel.hidden = YES;
    [_ldKeyboardPanel show];
}
- (void)ldKeyboardRequest:(NSNotification *)note {
    if (_ldKeyboardPanel.isVisible) [_ldKeyboardPanel hide];
    else [self ldShowKeyboard];
}
- (void)ldWindowsKey:(short)key {
    [_streamView ldSendChord:@[@0x5B, @(key)]];
}
- (void)ldTogglePanel {
    _ldPanel.hidden = !_ldPanel.hidden;
    if (!_ldPanel.hidden) [self ldOpen:@"操作"];
}
- (void)ldRefreshPeripherals:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([note.name isEqual:GCKeyboardDidDisconnectNotification]) [self->_streamView ldReleasePhysicalKeys];
        if ([note.name isEqual:GCMouseDidDisconnectNotification]) [self->_streamView ldReleaseMouseButtons];
        if (!self->_ldPanel.hidden && [self->_ldPage isEqual:@"外设"]) [self ldRenderPanel];
    });
}
- (void)ldRenderPanel {
    if (!_ldStack) return;
    LDClear(_ldStack);
    _ldStats = nil;
    __weak StreamFrameViewController *weak = self;
    [_ldStack addArrangedSubview:LDLabel(_ldPage,23,YES)];
    if ([_ldPage isEqual:@"操作"]) {
        BOOL tablet = [_streamView ldDirect];
        [_ldStack addArrangedSubview:LDButton(@"平板触控",tablet,^{[weak ldSetDirect:YES];})];
        [_ldStack addArrangedSubview:LDButton(@"鼠标模式",!tablet,^{[weak ldSetDirect:NO];})];
        [_ldStack addArrangedSubview:LDLabel(tablet ? @"轻点左键，原地长按右键。滑动只移动指针。" : @"单指移动指针，长按后滑动可拖拽。双指滑动滚屏。",15,NO)];
        for (NSString *page in @[@"画质",@"外设",@"连接"]) {
            [_ldStack addArrangedSubview:LDButton(page,NO,^{[weak ldOpen:page];})];
        }
        [_ldStack addArrangedSubview:LDButton(@"收起右栏",NO,^{[weak ldSetRailHidden:YES];})];
        [_ldStack addArrangedSubview:LDButton(@"断开并返回设备",NO,^{[weak returnToMainFrame];})];
        return;
    }
    [_ldStack addArrangedSubview:LDButton(@"‹ 返回操作",NO,^{[weak ldOpen:@"操作"];})];
    if ([_ldPage isEqual:@"外设"]) {
        NSMutableArray *pads = [NSMutableArray new];
        for (GCController *pad in GCController.controllers) [pads addObject:pad.vendorName ?: @"已连接"];
        [_ldStack addArrangedSubview:LDLabel(@"手柄",18,YES)];
        [_ldStack addArrangedSubview:LDLabel(pads.count ? [pads componentsJoinedByString:@"、"] : @"未检测到",16,NO)];
        GCKeyboard *keyboard = GCKeyboard.coalescedKeyboard;
        [_ldStack addArrangedSubview:LDLabel(@"实体键盘",18,YES)];
        [_ldStack addArrangedSubview:LDLabel(keyboard ? (keyboard.vendorName ?: @"已连接") : @"未检测到",16,NO)];
        NSMutableArray *mice = [NSMutableArray new];
        for (GCMouse *mouse in GCMouse.mice) [mice addObject:mouse.vendorName ?: @"已连接"];
        NSString *pointer = [_streamView ldSawPointerInput] ? @"本次会话已收到指针输入" : @"连接状态未知";
        [_ldStack addArrangedSubview:LDLabel(@"鼠标或触控板",18,YES)];
        [_ldStack addArrangedSubview:LDLabel(mice.count ? [mice componentsJoinedByString:@"、"] : pointer,16,NO)];
        BOOL enabled = [_streamView getCurrentOscState] != OnScreenControlsLevelOff;
        [_ldStack addArrangedSubview:LDButton(enabled ? @"隐藏屏幕手柄" : @"显示屏幕手柄",NO,^{[weak ldToggleGamepad];})];
    } else if ([_ldPage isEqual:@"连接"]) {
        [_ldStack addArrangedSubview:LDLabel([NSString stringWithFormat:@"地址路径  %@\n%@\n传输直连／中继  未测得",self.streamConfig.linkDeskRoute,self.streamConfig.host],16,NO)];
        _ldStats = LDLabel(@"正在等待串流样本…",15,NO);
        [_ldStack addArrangedSubview:_ldStats];
        [self ldUpdateStats];
    } else if ([_ldPage isEqual:@"画质"]) {
        NSDictionary *q = LDQuality();
        [_ldStack addArrangedSubview:LDLabel([NSString stringWithFormat:@"下次连接目标\n%@p · %@ fps · %@ kbps",q[@"height"],q[@"fps"],q[@"kbps"]],17,NO)];
        [_ldStack addArrangedSubview:LDButton(@"省带宽 · 720p30",NO,^{[weak ldQualityHeight:720 fps:30 kbps:5000];})];
        [_ldStack addArrangedSubview:LDButton(@"均衡 · 1080p60",NO,^{[weak ldQualityHeight:1080 fps:60 kbps:20000];})];
        [_ldStack addArrangedSubview:LDButton(@"清晰 · 1440p60",NO,^{[weak ldQualityHeight:1440 fps:60 kbps:30000];})];
        [_ldStack addArrangedSubview:LDButton(@"自定义帧率与码率",NO,^{[weak ldAdvanced];})];
        [_ldStack addArrangedSubview:LDButton(@"立即重连以应用",NO,^{[weak ldReconnect];})];
        _ldStats = LDLabel(@"正在等待串流样本…",15,NO);
        [_ldStack addArrangedSubview:_ldStats];
        [self ldUpdateStats];
    }
}
- (void)ldUpdateStats {
    if (_ldStats && !_ldPanel.hidden) _ldStats.text = [_streamMan getStatsOverlayText] ?: @"暂未取得串流样本";
}
- (void)ldOpen:(NSString *)page { _ldPage = page; [self ldRenderPanel]; }
- (void)ldSetDirect:(BOOL)direct { [_streamView ldSetDirect:direct]; [self ldRenderPanel]; }
- (void)ldToggleGamepad {
    [_streamView ldSetGamepad:[_streamView getCurrentOscState] == OnScreenControlsLevelOff];
    [self ldRenderPanel];
}
- (void)ldReconnect {
    if (self.linkDeskRetry) self.linkDeskRetry();
    [self returnToMainFrame];
}
- (void)ldQualityHeight:(NSInteger)height fps:(NSInteger)fps kbps:(NSInteger)kbps {
    [NSUserDefaults.standardUserDefaults setObject:@{@"height":@(height),@"fps":@(fps),@"kbps":@(kbps)} forKey:@"ld.quality"];
    [self ldRenderPanel];
}
- (void)ldAdvanced {
    NSDictionary *q = LDQuality();
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"下次连接画质" message:@"输入目标码率（500–150000 kbps），然后选择帧率。" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [q[@"kbps"] stringValue];
        field.keyboardType = UIKeyboardTypeNumberPad;
    }];
    for (NSNumber *fps in @[@30,@60]) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ fps",fps] style:0 handler:^(UIAlertAction *action) {
            NSString *s = [a.textFields.firstObject.text trim];
            NSInteger b = s.integerValue;
            if ([s rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location != NSNotFound || b < 500 || b > 150000) {
                LDMessage(self,@"无效码率",@"请输入 500 至 150000 的整数。"); return;
            }
            [self ldQualityHeight:[q[@"height"] integerValue] fps:fps.integerValue kbps:b];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)ldRetryAction:(UIAlertController *)alert {
    if (self.linkDeskRetry) [alert addAction:[UIAlertAction actionWithTitle:@"重新连接" style:0 handler:^(UIAlertAction *action){ [self ldReconnect]; }]];
}

