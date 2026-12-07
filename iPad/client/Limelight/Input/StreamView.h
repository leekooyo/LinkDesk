//
//  StreamView.h
//  Moonlight
//
//  Created by Cameron Gutman on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "ControllerSupport.h"
#import "OnScreenControls.h"
#import "Moonlight-Swift.h"
#import "StreamConfiguration.h"

#if !TARGET_OS_TV
FOUNDATION_EXPORT NSNotificationName const LDSessionToggleKeyboardNotification;
FOUNDATION_EXPORT NSNotificationName const LDSessionTextInputDismissedNotification;
FOUNDATION_EXPORT NSNotificationName const LDSessionPointerObservedNotification;
#endif

@protocol UserInteractionDelegate <NSObject>

- (void) userInteractionBegan;
- (void) userInteractionEnded;

@end

#if TARGET_OS_TV
@interface StreamView : UIView <X1KitMouseDelegate, UITextFieldDelegate>
#else
@interface StreamView : UIView <X1KitMouseDelegate, UITextFieldDelegate, UIPointerInteractionDelegate>
#endif

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig;
- (void) showOnScreenControls;
- (OnScreenControlsLevel) getCurrentOscState;

#if !TARGET_OS_TV
- (BOOL)ldIsSession;
- (void)ldToggleKeyboard;
- (void)ldVirtualKey:(short)key down:(BOOL)down;
- (void)ldReleaseVirtualKeys;
- (void)ldReleasePhysicalKeys;
- (void)ldReleaseMouseButtons;
- (void)ldSendChord:(NSArray<NSNumber *> *)keys;
- (void)ldSetTextInputVisible:(BOOL)visible;
- (BOOL)ldTextInputVisible;
- (CGRect)ldVideoRect;
- (BOOL)ldSawPointerInput;
- (BOOL)ldSendShortcutKey:(short)key modifierKey:(short)modifier flags:(unsigned char)flags;
- (BOOL)ldDirect;
- (void)ldSetDirect:(BOOL)direct;
- (void)ldSetGamepad:(BOOL)enabled;
- (void)ldReleaseInputs;
- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse;
#endif

@end
