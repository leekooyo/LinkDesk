#import "LDKeyboardPanel.h"
#import "StreamView.h"
#include <math.h>

static NSString *const LDShortcutDefaults = @"ld.keyboard.shortcuts.v1";

static UIColor *LDKeySurface(void) {
    return [UIColor colorWithRed:0.16 green:0.18 blue:0.22 alpha:1];
}

static UIColor *LDKeyAccent(void) {
    return [UIColor colorWithRed:0.40 green:0.71 blue:1 alpha:1];
}

static UIButton *LDKeyButton(NSString *text, NSString *identifier, CGFloat size) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:text forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    button.titleLabel.minimumScaleFactor = 0.55;
    button.accessibilityIdentifier = identifier;
    button.exclusiveTouch = NO;
    return button;
}

static UIStackView *LDKeyStack(UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *stack = [UIStackView new];
    stack.axis = axis;
    stack.spacing = spacing;
    return stack;
}

// One vocabulary drives the PC keys, the shortcut editor and persisted combinations.
static NSDictionary<NSString *, NSNumber *> *LDKeyCodes(void) {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *map = [@{
            @"Ctrl": @0xA2, @"Shift": @0xA0, @"Alt": @0xA4, @"Win": @0x5B,
            @"Backspace": @0x08, @"Tab": @0x09, @"Enter": @0x0D, @"Esc": @0x1B, @"Space": @0x20,
            @"PgUp": @0x21, @"PgDn": @0x22, @"End": @0x23, @"Home": @0x24,
            @"←": @0x25, @"↑": @0x26, @"→": @0x27, @"↓": @0x28,
            @"PrtSc": @0x2C, @"Ins": @0x2D, @"Del": @0x2E, @"Caps": @0x14,
            @";": @0xBA, @"=": @0xBB, @",": @0xBC, @"-": @0xBD, @".": @0xBE,
            @"/": @0xBF, @"`": @0xC0, @"[": @0xDB, @"\\": @0xDC, @"]": @0xDD, @"'": @0xDE
        } mutableCopy];
        for (unichar c = '0'; c <= 'Z'; c++) {
            if (c <= '9' || c >= 'A') map[[NSString stringWithCharacters:&c length:1]] = @(c);
        }
        for (NSInteger f = 1; f <= 12; f++) map[[NSString stringWithFormat:@"F%ld", (long)f]] = @(0x6F + f);
        keys = [map copy];
    });
    return keys;
}

static BOOL LDModifier(NSNumber *value) {
    return [@[@0xA2, @0xA0, @0xA4, @0x5B] containsObject:value];
}

static NSArray<NSString *> *LDParseChord(NSString *text) {
    NSMutableArray *names = [NSMutableArray array];
    NSArray *parts = [text componentsSeparatedByString:@"+"];
    for (NSString *part in parts) {
        NSString *token = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *match = nil;
        for (NSString *key in LDKeyCodes()) {
            if ([key caseInsensitiveCompare:token] == NSOrderedSame) { match = key; break; }
        }
        if (!match || [names containsObject:match]) return nil;
        if (names.count + 1 < parts.count && !LDModifier(LDKeyCodes()[match])) return nil;
        [names addObject:match];
    }
    return names.count ? names : nil;
}

static NSArray<NSDictionary *> *LDReadShortcuts(void) {
    id saved = [NSUserDefaults.standardUserDefaults objectForKey:LDShortcutDefaults];
    if ([saved isKindOfClass:NSArray.class]) {
        NSMutableArray *valid = [NSMutableArray array];
        for (id row in saved) {
            if ([row isKindOfClass:NSDictionary.class] && [row[@"name"] isKindOfClass:NSString.class] &&
                [row[@"chord"] isKindOfClass:NSString.class] && [row[@"name"] length] && LDParseChord(row[@"chord"])) {
                [valid addObject:row];
            }
        }
        return valid;
    }
    return @[
        @{@"chord": @"Ctrl+C", @"name": @"复制"}, @{@"chord": @"Ctrl+V", @"name": @"粘贴"},
        @{@"chord": @"Alt+Tab", @"name": @"切换应用"}, @{@"chord": @"Ctrl+A", @"name": @"全选"},
        @{@"chord": @"Ctrl+Z", @"name": @"撤销"}, @{@"chord": @"Ctrl+X", @"name": @"剪切"},
        @{@"chord": @"Ctrl+S", @"name": @"保存"}, @{@"chord": @"Win+D", @"name": @"显示桌面"},
        @{@"chord": @"Win+Tab", @"name": @"所有窗口"}, @{@"chord": @"Alt+F4", @"name": @"关闭窗口"},
        @{@"chord": @"Win+L", @"name": @"锁屏"}, @{@"chord": @"Win", @"name": @"Windows 开始菜单"},
        @{@"chord": @"Tab", @"name": @"下一项"}
    ];
}

@interface LDShortcutEditor : UITableViewController
@property (nonatomic, copy) void (^updated)(void);
@property (nonatomic, copy) void (^finished)(void);
@end

@implementation LDShortcutEditor {
    NSMutableArray<NSDictionary *> *_rows;
    UITextField *_name;
    UITextField *_chord;
    UILabel *_message;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"编辑快捷键";
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _rows = [LDReadShortcuts() mutableCopy];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"完成" style:UIBarButtonItemStyleDone target:self action:@selector(finish)];
    self.tableView.editing = YES;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _name = [UITextField new];
    _name.placeholder = @"名称，例如截图";
    _name.accessibilityLabel = @"快捷键名称";
    _chord = [UITextField new];
    _chord.placeholder = @"组合键，例如 Alt+A 或 Ctrl+Shift+S";
    _chord.accessibilityLabel = @"组合键";
    _chord.keyboardType = UIKeyboardTypeASCIICapable;
    _chord.autocorrectionType = UITextAutocorrectionTypeNo;
    _chord.smartQuotesType = UITextSmartQuotesTypeNo;
    _chord.smartDashesType = UITextSmartDashesTypeNo;
    _name.borderStyle = _chord.borderStyle = UITextBorderStyleRoundedRect;
    _message = [UILabel new];
    _message.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _message.textColor = UIColor.secondaryLabelColor;
    _message.text = @"用 + 连接按键。Alt+A 的作用由电脑上的应用决定。";
    _message.numberOfLines = 2;
    UIButton *add = LDKeyButton(@"添加快捷键", @"ld.keyboard.editor.add", 16);
    add.backgroundColor = LDKeySurface();
    add.layer.cornerRadius = 7;
    [add addTarget:self action:@selector(addShortcut) forControlEvents:UIControlEventTouchUpInside];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 180)];
    UIStackView *fields = LDKeyStack(UILayoutConstraintAxisVertical, 7);
    fields.translatesAutoresizingMaskIntoConstraints = NO;
    for (UIView *view in @[_name, _chord, _message, add]) [fields addArrangedSubview:view];
    [header addSubview:fields];
    [NSLayoutConstraint activateConstraints:@[
        [fields.leadingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.leadingAnchor],
        [fields.trailingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.trailingAnchor],
        [fields.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [add.heightAnchor constraintEqualToConstant:36]
    ]];
    self.tableView.tableHeaderView = header;
}

- (void)finish { [self dismissViewControllerAnimated:YES completion:self.finished]; }

- (void)save {
    [NSUserDefaults.standardUserDefaults setObject:_rows forKey:LDShortcutDefaults];
    if (self.updated) self.updated();
}

- (void)addShortcut {
    NSString *name = [_name.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSArray *keys = LDParseChord(_chord.text);
    if (!name.length || !keys.count) {
        _message.textColor = UIColor.systemOrangeColor;
        _message.text = @"请填写名称和有效按键。组合中先写 Ctrl、Shift、Alt 或 Win，再写目标键。";
        return;
    }
    NSString *chord = [keys componentsJoinedByString:@"+"];
    [_rows addObject:@{@"name": name, @"chord": chord}];
    [self save];
    [self.tableView reloadData];
    [self.view endEditing:YES];
    _name.text = _chord.text = @"";
    _message.textColor = UIColor.secondaryLabelColor;
    _message.text = [NSString stringWithFormat:@"已添加 %@ · %@", chord, name];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"shortcut"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"shortcut"];
    cell.textLabel.text = _rows[path.row][@"chord"];
    cell.detailTextLabel.text = _rows[path.row][@"name"];
    cell.showsReorderControl = YES;
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete) return;
    [_rows removeObjectAtIndex:path.row];
    [self save];
    [tableView deleteRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)path { return YES; }

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSDictionary *row = _rows[from.row];
    [_rows removeObjectAtIndex:from.row];
    [_rows insertObject:row atIndex:to.row];
    [self save];
}
@end

@interface LDShortcutLayout : UICollectionViewFlowLayout
@end
@implementation LDShortcutLayout
- (instancetype)init {
    if ((self = [super init])) {
        self.minimumInteritemSpacing = 8;
        self.minimumLineSpacing = 8;
    }
    return self;
}
- (void)prepareLayout {
    CGFloat width = self.collectionView.bounds.size.width;
    NSInteger columns = MAX(1, MIN(8, (NSInteger)((width + 8) / 125)));
    CGSize size = CGSizeMake(MAX(1, floor((width - (columns - 1) * 8) / columns)), 62);
    if (!CGSizeEqualToSize(self.itemSize, size)) self.itemSize = size;
    [super prepareLayout];
}
- (BOOL)shouldInvalidateLayoutForBoundsChange:(CGRect)bounds {
    return self.collectionView.bounds.size.width != bounds.size.width;
}
@end

@interface LDShortcutCell : UICollectionViewCell
@property (nonatomic, strong) UILabel *chord;
@property (nonatomic, strong) UILabel *name;
@end
@implementation LDShortcutCell
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = LDKeySurface();
        self.layer.cornerRadius = 9;
        _chord = [UILabel new];
        _chord.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
        _chord.textColor = UIColor.whiteColor;
        _chord.minimumScaleFactor = 0.58;
        _chord.adjustsFontSizeToFitWidth = YES;
        _name = [UILabel new];
        _name.font = [UIFont systemFontOfSize:12];
        _name.textColor = [UIColor colorWithWhite:0.8 alpha:1];
        UIStackView *titles = LDKeyStack(UILayoutConstraintAxisVertical, 3);
        titles.translatesAutoresizingMaskIntoConstraints = NO;
        [titles addArrangedSubview:_chord];
        [titles addArrangedSubview:_name];
        [self.contentView addSubview:titles];
        [NSLayoutConstraint activateConstraints:@[
            [titles.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:10],
            [titles.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-10],
            [titles.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor]
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = highlighted ? UIColor.systemBlueColor : LDKeySurface();
}
@end

typedef NS_ENUM(NSInteger, LDKeyboardTab) { LDTabIME, LDTabShortcuts, LDTabPC };

@interface LDKeyboardPanel () <UICollectionViewDataSource, UICollectionViewDelegate, UIAdaptivePresentationControllerDelegate>
@end

@implementation LDKeyboardPanel {
    __weak StreamView *_stream;
    __weak UIViewController *_presenter;
    UIView *_panel;
    UIStackView *_column;
    __weak UINavigationController *_editor;
    UICollectionView *_grid;
    NSArray<NSDictionary *> *_shortcuts;
    LDKeyboardTab _tab;
    BOOL _secondPage;
    BOOL _comboMode;
    NSMutableOrderedSet<NSNumber *> *_latched;
    NSMutableSet<UIButton *> *_held;
    NSMutableArray<UIButton *> *_modifierButtons;
}

- (instancetype)initWithStreamView:(StreamView *)stream presenter:(UIViewController *)presenter {
    if ((self = [super init])) {
        _stream = stream;
        _presenter = presenter;
        _latched = [NSMutableOrderedSet orderedSet];
        _held = [NSMutableSet set];
        _modifierButtons = [NSMutableArray array];
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserver:self selector:@selector(dismissedIME:) name:LDSessionTextInputDismissedNotification object:stream];
        [center addObserver:self selector:@selector(backgrounded:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}

- (BOOL)isVisible { return _panel != nil; }

- (void)show {
    if (_panel || !_presenter.view) return;
    [self buildPanel];
    if (self.visibilityChanged) self.visibilityChanged(YES);
    if (_tab == LDTabIME) [_stream ldSetTextInputVisible:YES];
}

- (void)hide {
    if (!_panel) return;
    [self removePanel];
    [self resetKeys];
    [_stream ldSetTextInputVisible:NO];
    if (_editor.presentingViewController) [_editor.presentingViewController dismissViewControllerAnimated:NO completion:nil];
    _editor = nil;
    if (self.visibilityChanged) self.visibilityChanged(NO);
}

- (void)backgrounded:(NSNotification *)note { [self hide]; }
- (void)dismissedIME:(NSNotification *)note {
    if (_tab == LDTabIME && _panel) [self hide];
}

- (void)removePanel {
    [_panel removeFromSuperview];
    _panel = nil;
    _column = nil;
    _grid = nil;
    [_modifierButtons removeAllObjects];
}

- (void)resetKeys {
    [_stream ldReleaseVirtualKeys];
    for (UIButton *button in _held) button.backgroundColor = LDKeySurface();
    [_held removeAllObjects];
    [_latched removeAllObjects];
    [self updateModifiers];
}

- (void)selectTab:(UIButton *)button {
    LDKeyboardTab next = (LDKeyboardTab)button.tag;
    if (next == _tab) {
        if (next == LDTabIME && ![_stream ldTextInputVisible]) [_stream ldSetTextInputVisible:YES];
        return;
    }
    LDKeyboardTab previous = _tab;
    _tab = next;
    [self resetKeys];
    if (previous == LDTabIME) [_stream ldSetTextInputVisible:NO];
    [self removePanel];
    [self buildPanel];
    if (next == LDTabIME) [_stream ldSetTextInputVisible:YES];
}

- (void)buildPanel {
    UIView *host = _presenter.view;
    _panel = [UIView new];
    _panel.backgroundColor = [UIColor colorWithRed:0.085 green:0.10 blue:0.13 alpha:1];
    _panel.accessibilityIdentifier = @"ld.keyboard.panel";
    _panel.translatesAutoresizingMaskIntoConstraints = NO;
    _panel.layer.cornerRadius = 12;
    _panel.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    [_panel setClipsToBounds:YES];
    [host addSubview:_panel];
    UILayoutGuide *safe = host.safeAreaLayoutGuide;
    _column = LDKeyStack(UILayoutConstraintAxisVertical, 6);
    _column.translatesAutoresizingMaskIntoConstraints = NO;
    [_panel addSubview:_column];
    // A docked system keyboard is tracked throughout its animation. With a hardware or
    // floating keyboard the guide rests at the bottom edge of this scene's safe area.
    UILayoutGuide *keyboard = host.window ? host.window.keyboardLayoutGuide : host.keyboardLayoutGuide;
    NSLayoutYAxisAnchor *bottom = (_tab == LDTabIME) ? keyboard.topAnchor : safe.bottomAnchor;
    [NSLayoutConstraint activateConstraints:@[
        [_panel.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [_panel.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [_panel.bottomAnchor constraintEqualToAnchor:bottom],
        [_column.leadingAnchor constraintEqualToAnchor:_panel.leadingAnchor constant:10],
        [_column.trailingAnchor constraintEqualToAnchor:_panel.trailingAnchor constant:-10],
        [_column.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:3],
        [_column.bottomAnchor constraintEqualToAnchor:_panel.bottomAnchor constant:-4]
    ]];
    [self addTabs];
    if (_tab == LDTabIME) return;
    NSLayoutConstraint *desired = [_panel.heightAnchor constraintEqualToAnchor:safe.heightAnchor multiplier:0.42];
    desired.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[desired, [_panel.heightAnchor constraintLessThanOrEqualToConstant:360]]];
    if (_tab == LDTabShortcuts) [self addShortcuts]; else [self addPCKeys];
}

- (void)addTabs {
    UIStackView *bar = LDKeyStack(UILayoutConstraintAxisHorizontal, 6);
    [_column addArrangedSubview:bar];
    [bar.heightAnchor constraintEqualToConstant:43].active = YES;
    NSArray *titles = @[@"输入法", @"快捷键", @"电脑键盘"];
    NSArray *ids = @[@"ime", @"shortcuts", @"pc"];
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        UIButton *tab = LDKeyButton(titles[i], [@"ld.keyboard.tab." stringByAppendingString:ids[i]], 16);
        tab.tag = i;
        [tab addTarget:self action:@selector(selectTab:) forControlEvents:UIControlEventTouchUpInside];
        [bar addArrangedSubview:tab];
        NSLayoutConstraint *width = [tab.widthAnchor constraintEqualToConstant:i == LDTabPC ? 100 : 76];
        width.priority = UILayoutPriorityDefaultHigh;
        width.active = YES;
        if (_tab == i) {
            [tab setTitleColor:LDKeyAccent() forState:UIControlStateNormal];
            tab.accessibilityTraits |= UIAccessibilityTraitSelected;
            UIView *underline = [UIView new];
            underline.userInteractionEnabled = NO;
            underline.backgroundColor = LDKeyAccent();
            underline.translatesAutoresizingMaskIntoConstraints = NO;
            [tab addSubview:underline];
            [NSLayoutConstraint activateConstraints:@[
                [underline.leadingAnchor constraintEqualToAnchor:tab.leadingAnchor constant:5],
                [underline.trailingAnchor constraintEqualToAnchor:tab.trailingAnchor constant:-5],
                [underline.bottomAnchor constraintEqualToAnchor:tab.bottomAnchor],
                [underline.heightAnchor constraintEqualToConstant:2]
            ]];
        }
    }
    [bar addArrangedSubview:[UIView new]];
    if (_tab == LDTabShortcuts) {
        UIButton *edit = LDKeyButton(@"编辑", @"ld.keyboard.shortcuts.edit", 15);
        [edit addTarget:self action:@selector(editShortcuts) forControlEvents:UIControlEventTouchUpInside];
        [bar addArrangedSubview:edit];
        [edit.widthAnchor constraintGreaterThanOrEqualToConstant:42].active = YES;
    }
    UIButton *close = LDKeyButton(@"×", @"ld.keyboard.close", 26);
    close.accessibilityLabel = @"关闭键盘";
    [close addTarget:self action:@selector(hide) forControlEvents:UIControlEventTouchUpInside];
    [bar addArrangedSubview:close];
    [close.widthAnchor constraintEqualToConstant:44].active = YES;
}

- (void)addShortcuts {
    _shortcuts = LDReadShortcuts();
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:[LDShortcutLayout new]];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.delegate = self;
    _grid.dataSource = self;
    [_grid registerClass:LDShortcutCell.class forCellWithReuseIdentifier:@"tile"];
    [_column addArrangedSubview:_grid];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section { return _shortcuts.count; }

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)path {
    LDShortcutCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"tile" forIndexPath:path];
    NSDictionary *row = _shortcuts[path.item];
    cell.chord.text = row[@"chord"];
    cell.name.text = row[@"name"];
    cell.accessibilityIdentifier = [@"ld.keyboard.shortcut." stringByAppendingString:cell.chord.text];
    cell.accessibilityLabel = [NSString stringWithFormat:@"%@，%@", cell.chord.text, cell.name.text];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)path {
    NSArray *names = LDParseChord(_shortcuts[path.item][@"chord"]);
    NSMutableArray *codes = [NSMutableArray arrayWithCapacity:names.count];
    for (NSString *name in names) [codes addObject:LDKeyCodes()[name]];
    if (codes.count) [_stream ldSendChord:codes];
    [collectionView deselectItemAtIndexPath:path animated:NO];
}

- (void)editShortcuts {
    if (_presenter.presentedViewController) return;
    [self resetKeys];
    [_stream ldReleasePhysicalKeys];
    [_stream resignFirstResponder];
    LDShortcutEditor *editor = [[LDShortcutEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    __weak LDKeyboardPanel *weakSelf = self;
    editor.updated = ^{ [weakSelf reloadShortcuts]; };
    editor.finished = ^{ [weakSelf editorClosed]; };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _editor = nav;
    [_presenter presentViewController:nav animated:YES completion:nil];
    nav.presentationController.delegate = self;
}

- (void)editorClosed {
    _editor = nil;
    if (_stream.window && ![_stream ldTextInputVisible]) [_stream becomeFirstResponder];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)controller { [self editorClosed]; }

- (void)reloadShortcuts {
    _shortcuts = LDReadShortcuts();
    [_grid reloadData];
}

- (void)addPCKeys {
    UIStackView *toolbar = LDKeyStack(UILayoutConstraintAxisHorizontal, 8);
    [_column addArrangedSubview:toolbar];
    [toolbar.heightAnchor constraintEqualToConstant:32].active = YES;
    UIButton *combo = LDKeyButton(_comboMode ? @"组合键模式 · 开" : @"组合键模式 · 关", @"ld.keyboard.pc.combo", 14);
    if (_comboMode) {
        [combo setTitleColor:LDKeyAccent() forState:UIControlStateNormal];
        combo.accessibilityTraits |= UIAccessibilityTraitSelected;
    }
    [combo addTarget:self action:@selector(toggleComboMode) forControlEvents:UIControlEventTouchUpInside];
    [toolbar addArrangedSubview:combo];
    [toolbar addArrangedSubview:[UIView new]];
    UIButton *page = LDKeyButton(_secondPage ? @"‹  上一页   2/2" : @"1/2   下一页  ›", @"ld.keyboard.pc.page", 14);
    [page setTitleColor:LDKeyAccent() forState:UIControlStateNormal];
    [page addTarget:self action:@selector(turnPage) forControlEvents:UIControlEventTouchUpInside];
    [toolbar addArrangedSubview:page];
    NSArray<NSArray<NSString *> *> *rows;
    if (!_secondPage) {
        rows = @[
            @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"0", @"Backspace"],
            @[@"Q", @"W", @"E", @"R", @"T", @"Y", @"U", @"I", @"O", @"P"],
            @[@"A", @"S", @"D", @"F", @"G", @"H", @"J", @"K", @"L", @"Enter"],
            @[@"Shift", @"Z", @"X", @"C", @"V", @"B", @"N", @"M"],
            @[@"Ctrl", @"Win", @"Alt", @"Space"]
        ];
    } else {
        rows = @[
            @[@"Esc", @"F1", @"F2", @"F3", @"F4", @"F5", @"F6", @"F7", @"F8", @"F9", @"F10", @"F11", @"F12"],
            @[@"Tab", @"`", @"-", @"=", @"[", @"]", @"\\", @";", @"'", @",", @".", @"/"],
            @[@"Caps", @"PrtSc", @"Ins", @"Del", @"Home", @"End", @"PgUp", @"PgDn"],
            @[@"Ctrl", @"Win", @"Alt", @"Shift", @"←", @"↑", @"↓", @"→"]
        ];
    }
    UIStackView *keyboard = LDKeyStack(UILayoutConstraintAxisVertical, 5);
    keyboard.distribution = UIStackViewDistributionFillEqually;
    [_column addArrangedSubview:keyboard];
    for (NSArray<NSString *> *names in rows) {
        UIStackView *row = LDKeyStack(UILayoutConstraintAxisHorizontal, 4);
        [keyboard addArrangedSubview:row];
        // Space occupies the free width of the bottom row; other rows are uniform.
        BOOL hasSpace = [names.lastObject isEqualToString:@"Space"];
        row.distribution = hasSpace ? UIStackViewDistributionFill : UIStackViewDistributionFillEqually;
        for (NSString *name in names) {
            NSString *label = [name isEqualToString:@"Space"] ? @"空格" : name;
            UIButton *key = LDKeyButton(label, [@"ld.keyboard.key." stringByAppendingString:name], 17);
            key.backgroundColor = LDKeySurface();
            key.layer.cornerRadius = 7;
            key.tag = LDKeyCodes()[name].integerValue;
            [key addTarget:self action:@selector(keyDown:) forControlEvents:UIControlEventTouchDown];
            [key addTarget:self action:@selector(keyUp:) forControlEvents:UIControlEventTouchUpInside];
            [key addTarget:self action:@selector(keyOutside:) forControlEvents:UIControlEventTouchUpOutside];
            [key addTarget:self action:@selector(keyCancelled:) forControlEvents:UIControlEventTouchCancel];
            if (LDModifier(@(key.tag))) [_modifierButtons addObject:key];
            [row addArrangedSubview:key];
            if (hasSpace && ![name isEqualToString:@"Space"]) {
                [key.widthAnchor constraintEqualToAnchor:row.widthAnchor multiplier:0.13].active = YES;
            }
        }
    }
    [self updateModifiers];
}

- (void)rebuildPC {
    [self resetKeys];
    [self removePanel];
    [self buildPanel];
}

- (void)turnPage {
    _secondPage = !_secondPage;
    [self rebuildPC];
}

- (void)toggleComboMode {
    _comboMode = !_comboMode;
    [self rebuildPC];
}

- (void)updateModifiers {
    for (UIButton *key in _modifierButtons) {
        BOOL selected = [_latched containsObject:@(key.tag)] || [_held containsObject:key];
        key.backgroundColor = selected ? UIColor.systemBlueColor : LDKeySurface();
        if (selected) key.accessibilityTraits |= UIAccessibilityTraitSelected;
        else key.accessibilityTraits &= ~UIAccessibilityTraitSelected;
    }
}

- (void)keyDown:(UIButton *)key {
    if (_comboMode || [_held containsObject:key]) return;
    [_held addObject:key];
    [_stream ldVirtualKey:(short)key.tag down:YES];
    key.backgroundColor = UIColor.systemBlueColor;
}

- (void)releaseKey:(UIButton *)key {
    if (![_held containsObject:key]) return;
    [_held removeObject:key];
    [_stream ldVirtualKey:(short)key.tag down:NO];
    key.backgroundColor = LDKeySurface();
}

- (void)keyUp:(UIButton *)key {
    if (!_comboMode) { [self releaseKey:key]; return; }
    NSNumber *value = @(key.tag);
    if (LDModifier(value)) {
        if ([_latched containsObject:value]) [_latched removeObject:value];
        else [_latched addObject:value];
    } else {
        [_stream ldSendChord:[_latched.array arrayByAddingObject:value]];
        [_latched removeAllObjects];
    }
    [self updateModifiers];
}

- (void)keyOutside:(UIButton *)key { [self releaseKey:key]; }
- (void)keyCancelled:(UIButton *)key { [self resetKeys]; }
@end
