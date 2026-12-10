#ifndef LD_QR_SCAN_VIEW_CONTROLLER_H
#define LD_QR_SCAN_VIEW_CONTROLLER_H
#import <UIKit/UIKit.h>

/** Presents the offline scanner. This controller has no host, route, or success callback. */
@interface LDQrScanViewController : UIViewController
+ (BOOL)hasCamera;
@end
#endif
