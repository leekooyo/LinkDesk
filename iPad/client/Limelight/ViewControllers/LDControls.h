// LinkDesk iPad additions. GPL-3.0-or-later; see LICENSE.txt.
#import <UIKit/UIKit.h>
#import "StreamConfiguration.h"

static inline UIColor *LDMint(void) {
    return [UIColor colorWithRed:0.62 green:0.94 blue:0.77 alpha:1];
}
static inline UIColor *LDPanelColor(void) {
    return [UIColor colorWithRed:0.10 green:0.14 blue:0.15 alpha:0.98];
}
static inline UILabel *LDLabel(NSString *text, CGFloat size, BOOL bold) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:bold ? UIFontWeightSemibold : UIFontWeightRegular];
    label.textColor = UIColor.whiteColor;
    label.numberOfLines = 0;
    return label;
}
static inline UIButton *LDButton(NSString *title, BOOL primary, void (^tap)(void)) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:primary ? UIColor.blackColor : LDMint() forState:UIControlStateNormal];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.contentEdgeInsets = UIEdgeInsetsMake(4, 14, 4, 14);
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    button.layer.cornerRadius = 10;
    button.backgroundColor = primary ? LDMint() : LDPanelColor();
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { tap(); }] forControlEvents:UIControlEventTouchUpInside];
    return button;
}
static inline UIStackView *LDColumn(UIView *parent, CGFloat inset) {
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [parent addSubview:scroll];
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:parent.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:parent.safeAreaLayoutGuide.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:inset],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-inset],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:inset],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-inset],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-2*inset]
    ]];
    return stack;
}
static inline void LDClear(UIStackView *stack) {
    for (UIView *view in stack.arrangedSubviews) [view removeFromSuperview];
}
static inline NSDictionary *LDQuality(void) {
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:@"ld.quality"] ?:
            @{@"height":@1080, @"fps":@60, @"kbps":@20000};
}
static inline void LDApplyQuality(StreamConfiguration *config) {
    NSDictionary *profile = LDQuality();
    config.height = [profile[@"height"] intValue];
    config.width = config.height * 16 / 9;
    config.frameRate = [profile[@"fps"] intValue];
    config.bitRate = [profile[@"kbps"] intValue];
}
static inline void LDMessage(UIViewController *vc, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:alert animated:YES completion:nil];
}

