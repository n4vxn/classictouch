#import <UIKit/UIKit.h>
#import "IPCWheelControlView.h"
#import "IPCClassicView.h"

@class IPCMenuScreen;
@class IPCAudioController;

@protocol IPCClassicRootDelegate <NSObject>
- (void)classicRootDidRequestExit:(id)controller;
@optional
// Stage 2 shell actions. The root only calls these when the delegate
// implements them, so the Stage 1 overlay keeps its existing exit behaviour.
- (void)classicRootDidRequestRestart:(id)controller;
- (void)classicRootDidRequestExitToStock:(id)controller;
- (void)classicRootDidRequestReboot:(id)controller;
- (void)classicRootDidRequestPowerOff:(id)controller;
- (void)classicRootDidRequestReturnToClassicOS:(id)controller;
@end

@interface IPCClassicRootViewController : UIViewController <IPCWheelControlDelegate, IPCClassicViewTapDelegate> {
    id<IPCClassicRootDelegate> _exitDelegate;
    BOOL _standalone;
    IPCClassicView *_viewport;
    IPCWheelControlView *_wheel;
    CGPoint _hidScrollLast;
    BOOL _hidScrollValid;
    BOOL _hidScrollRing;
    float _hidScrollAccum;
    BOOL _hidDragMarked;
    CGPoint _hidDownPoint;
    BOOL _hidHadMove;
    NSInteger _cfDirection;
    CGFloat _cfArcAccum;
    NSTimeInterval _cfLastStepTime;
    IPCAudioController *_audio;
    IPCMenuScreen *_rootScreen;
    NSMutableArray *_screens;
    NSTimer *_timer;
    NSInteger _batteryTick;
}

@property (nonatomic, assign) id<IPCClassicRootDelegate> exitDelegate;
@property (nonatomic, assign) BOOL standalone;
@property (nonatomic, readonly) IPCMenuScreen *currentScreen;

- (id)initWithExitDelegate:(id<IPCClassicRootDelegate>)delegate;
- (void)refreshFromAudio;
- (void)rebuildScreens;
- (void)stop;
- (void)handleHardwareMenuButton;
- (void)handleHardwareMenuLongPress;

@end
