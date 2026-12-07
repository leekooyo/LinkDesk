//
//  AbsoluteTouchHandler.m
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "AbsoluteTouchHandler.h"
#import "LDTabletGesture.h"

#include <Limelight.h>

// How long the fingers must be stationary to start a right click
#define LONG_PRESS_ACTIVATION_DELAY 0.650f

// How far the finger can move before it cancels a right click
#define LONG_PRESS_ACTIVATION_DELTA 0.01f

// How long the double tap deadzone stays in effect between touch up and touch down
#define DOUBLE_TAP_DEAD_ZONE_DELAY 0.250f

// How far the finger can move before it can override the double tap deadzone
#define DOUBLE_TAP_DEAD_ZONE_DELTA 0.025f

@interface AbsoluteTouchHandler () <UIGestureRecognizerDelegate>
@end

@implementation AbsoluteTouchHandler {
    __weak StreamView* view;
    
    NSTimer* longPressTimer;
    UITouch* lastTouchDown;
    CGPoint lastTouchDownLocation;
    UITouch* lastTouchUp;
    CGPoint lastTouchUpLocation;

    LDTabletGesture tabletGesture;
    UITouch *tabletFinger;
    UITapGestureRecognizer *windowTouchObserver;
    CGRect keyboardScreenFrame;
}

- (id)initWithView:(StreamView*)view {
    self = [self init];
    if (self) {
        self->view = view;
        if (view.ldIsSession) {
            keyboardScreenFrame = CGRectNull;
            NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
            [center addObserver:self selector:@selector(ldKeyboardFrameChanged:)
                           name:UIKeyboardWillChangeFrameNotification object:nil];
            [center addObserver:self selector:@selector(ldKeyboardFrameChanged:)
                           name:UIKeyboardDidHideNotification object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [windowTouchObserver.view removeGestureRecognizer:windowTouchObserver];
    [longPressTimer invalidate];
}

- (void)ldCancelGesture {
    LDTabletCancel(&tabletGesture);
    [longPressTimer invalidate];
    longPressTimer = nil;
    tabletFinger = nil;
}

- (void)ldKeyboardFrameChanged:(NSNotification *)note {
    UIWindow *window = view.window;
    if ([note.object isKindOfClass:UIScreen.class] && window && note.object != window.screen) return;
    NSValue *value = note.userInfo[UIKeyboardFrameEndUserInfoKey];
    keyboardScreenFrame = [note.name isEqualToString:UIKeyboardDidHideNotification] || !value ?
                          CGRectNull : value.CGRectValue;
    if (tabletFinger) {
        short x, y;
        if (![self ldMapLocation:[tabletFinger locationInView:view] hostX:&x hostY:&y]) {
            [self ldCancelGesture];
        }
    }
}

- (void)ldObserveWindowTouches {
    UIWindow *window = view.window;
    if (!window || windowTouchObserver.view == window) return;
    [windowTouchObserver.view removeGestureRecognizer:windowTouchObserver];
    windowTouchObserver = [[UITapGestureRecognizer alloc] initWithTarget:nil action:nil];
    windowTouchObserver.allowedTouchTypes = @[@(UITouchTypeDirect)];
    windowTouchObserver.cancelsTouchesInView = NO;
    windowTouchObserver.delaysTouchesBegan = NO;
    windowTouchObserver.delaysTouchesEnded = NO;
    windowTouchObserver.delegate = self;
    [window addGestureRecognizer:windowTouchObserver];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    // A finger on a sibling button never reaches StreamView's responder methods.
    if (recognizer == windowTouchObserver && tabletFinger && touch != tabletFinger) {
        [self ldCancelGesture];
    }
    return NO;
}

- (BOOL)ldMapLocation:(CGPoint)point hostX:(short *)x hostY:(short *)y {
    UIWindow *window = view.window;
    if (!window) return NO;
    UIView *hit = [window hitTest:[view convertPoint:point toView:window] withEvent:nil];
    if (hit != view) return NO;
    if (!CGRectIsNull(keyboardScreenFrame)) {
        CGRect keyboard = [window.screen.coordinateSpace convertRect:keyboardScreenFrame
                                                   toCoordinateSpace:view];
        if (CGRectContainsPoint(keyboard, point)) return NO;
    }
    // A keyboard may already be visible when switching from another touch mode.
    if (@available(iOS 15.0, *)) {
        CGRect keyboard = view.keyboardLayoutGuide.layoutFrame;
        if (keyboard.size.height > view.safeAreaInsets.bottom && CGRectContainsPoint(keyboard, point)) {
            return NO;
        }
    }
    CGRect rect = view.ldVideoRect;
    return LDTabletMapPoint(rect.origin.x, rect.origin.y, rect.size.width, rect.size.height,
                            point.x, point.y, x, y);
}

- (void)ldSendActions:(unsigned)actions x:(short)x y:(short)y {
    if (actions & LDTabletPosition) {
        LiSendMousePositionEvent(x, y, LDTabletReferenceSize, LDTabletReferenceSize);
    }
    if (actions & (LDTabletLeftClick | LDTabletRightClick)) {
        int button = (actions & LDTabletLeftClick) ? BUTTON_LEFT : BUTTON_RIGHT;
        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, button);
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, button);
    }
}

- (void)ldSample:(UITouch *)touch time:(NSTimeInterval)time ending:(BOOL)ending {
    CGPoint point = [touch locationInView:view];
    short x = 0, y = 0;
    BOOL inside = [self ldMapLocation:point hostX:&x hostY:&y];
    unsigned actions = LDTabletSample(&tabletGesture, point.x, point.y, time, inside, ending);
    [self ldSendActions:actions x:x y:y];
    if (tabletGesture.phase != LDTabletPending) {
        [longPressTimer invalidate];
        longPressTimer = nil;
    }
    if (tabletGesture.phase == LDTabletIdle) tabletFinger = nil;
}

- (void)ldScheduleLongPress {
    NSTimeInterval remaining = tabletGesture.deadline - NSProcessInfo.processInfo.systemUptime;
    longPressTimer = [NSTimer timerWithTimeInterval:MAX(0.0, remaining) target:self
                                           selector:@selector(ldLongPressTimer:) userInfo:nil repeats:NO];
    [NSRunLoop.mainRunLoop addTimer:longPressTimer forMode:NSRunLoopCommonModes];
}

- (void)ldLongPressTimer:(NSTimer *)timer {
    if (timer != longPressTimer || !tabletFinger) return;
    if (tabletFinger.phase == UITouchPhaseCancelled || tabletFinger.phase == UITouchPhaseEnded) return;
    [self ldSample:tabletFinger time:NSProcessInfo.processInfo.systemUptime ending:NO];
    if (tabletGesture.phase == LDTabletPending) [self ldScheduleLongPress];
}

- (void)ldBegin:(NSSet<UITouch *> *)touches event:(UIEvent *)event {
    UITouch *finger = nil;
    for (UITouch *touch in touches) {
        if (touch.type == UITouchTypeDirect) { finger = touch; break; }
    }
    if (!finger) return;
    [self ldObserveWindowTouches];
    NSUInteger fingerCount = 0;
    for (UITouch *touch in event.allTouches) {
        if (touch.type == UITouchTypeDirect && touch.phase != UITouchPhaseEnded &&
            touch.phase != UITouchPhaseCancelled) fingerCount++;
    }
    CGPoint point = [finger locationInView:view];
    short x = 0, y = 0;
    BOOL inside = [self ldMapLocation:point hostX:&x hostY:&y];
    [self ldCancelGesture];
    unsigned actions = LDTabletBegin(&tabletGesture, point.x, point.y, finger.timestamp, fingerCount, inside);
    if (!actions) return;
    tabletFinger = finger;
    [self ldSendActions:actions x:x y:y];
    [self ldScheduleLongPress];
}

- (void)ldUpdate:(NSSet<UITouch *> *)touches event:(UIEvent *)event ending:(BOOL)ending {
    UITouch *finger = tabletFinger;
    if (!finger || ![touches containsObject:finger]) return;
    for (UITouch *other in event.allTouches) {
        if (other != finger && other.type == UITouchTypeDirect) {
            [self ldCancelGesture];
            return;
        }
    }
    // Include intermediate positions so crossing the threshold and returning within one
    // delivered event still prevents a click. The final sample also checks the lift point.
    NSArray<UITouch *> *samples = [event coalescedTouchesForTouch:finger];
    for (NSUInteger i = 0; i + 1 < samples.count && tabletFinger; i++) {
        UITouch *sample = samples[i];
        [self ldSample:sample time:sample.timestamp ending:NO];
    }
    if (tabletFinger) [self ldSample:finger time:finger.timestamp ending:ending];
}

- (void)onLongPressStart:(NSTimer*)timer {
    // Raise the left click and start a right click
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_RIGHT);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    if (view.ldIsSession) {
        [self ldBegin:touches event:event];
        return;
    }
    // Ignore touch down events with more than one finger
    if ([[event allTouches] count] > 1) {
        return;
    }
    
    UITouch* touch = [touches anyObject];
    CGPoint touchLocation = [touch locationInView:view];
    
    // Don't reposition for finger down events within the deadzone. This makes double-clicking easier.
    if (touch.timestamp - lastTouchUp.timestamp > DOUBLE_TAP_DEAD_ZONE_DELAY ||
        sqrt(pow((touchLocation.x / view.bounds.size.width) - (lastTouchUpLocation.x / view.bounds.size.width), 2) +
             pow((touchLocation.y / view.bounds.size.height) - (lastTouchUpLocation.y / view.bounds.size.height), 2)) > DOUBLE_TAP_DEAD_ZONE_DELTA) {
        [view updateCursorLocation:touchLocation isMouse:NO];
    }
    
    // Press the left button down
    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
    
    // Start the long press timer
    longPressTimer = [NSTimer scheduledTimerWithTimeInterval:LONG_PRESS_ACTIVATION_DELAY
                                                      target:self
                                                    selector:@selector(onLongPressStart:)
                                                    userInfo:nil
                                                     repeats:NO];
    
    lastTouchDown = touch;
    lastTouchDownLocation = touchLocation;
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    if (view.ldIsSession) {
        [self ldUpdate:touches event:event ending:NO];
        return;
    }
    // Ignore touch move events with more than one finger
    if ([[event allTouches] count] > 1) {
        return;
    }
    
    UITouch* touch = [touches anyObject];
    CGPoint touchLocation = [touch locationInView:view];
    
    if (sqrt(pow((touchLocation.x / view.bounds.size.width) - (lastTouchDownLocation.x / view.bounds.size.width), 2) +
             pow((touchLocation.y / view.bounds.size.height) - (lastTouchDownLocation.y / view.bounds.size.height), 2)) > LONG_PRESS_ACTIVATION_DELTA) {
        // Moved too far since touch down. Cancel the long press timer.
        [longPressTimer invalidate];
        longPressTimer = nil;
    }
    
    [view updateCursorLocation:[[touches anyObject] locationInView:view] isMouse:NO];
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    if (view.ldIsSession) {
        [self ldUpdate:touches event:event ending:YES];
        return;
    }
    // Only fire this logic if all touches have ended
    if ([[event allTouches] count] == [touches count]) {
        // Cancel the long press timer
        [longPressTimer invalidate];
        longPressTimer = nil;

        // Left button up on finger up
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);

        // Raise right button too in case we triggered a long press gesture
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_RIGHT);
        
        // Remember this last touch for touch-down deadzoning
        lastTouchUp = [touches anyObject];
        lastTouchUpLocation = [lastTouchUp locationInView:view];
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    if (view.ldIsSession) {
        if (!event || [touches containsObject:tabletFinger]) [self ldCancelGesture];
        return;
    }
    [longPressTimer invalidate];
    longPressTimer = nil;
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_RIGHT);
    lastTouchDown = nil;
    lastTouchUp = nil;
}

@end
