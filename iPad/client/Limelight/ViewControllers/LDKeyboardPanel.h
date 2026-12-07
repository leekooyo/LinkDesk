#import <UIKit/UIKit.h>

@class StreamView;

@interface LDKeyboardPanel : NSObject
- (instancetype)initWithStreamView:(StreamView *)stream presenter:(UIViewController *)presenter;
@property (nonatomic, copy) void (^visibilityChanged)(BOOL visible);
- (void)show;
- (void)hide;
- (BOOL)isVisible;
@end
