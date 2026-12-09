// UI coordinator for ClassicTouch.
//
// Owns the navigation stack, action dispatch and audio/preview updates. It
// does not build screens (IPCMenuBuilder) or translate HID touches
// (IPCWheelInputController); both are injected at viewDidLoad. System actions
// are forwarded to IPCClassicRootDelegate so shell and standalone can differ.
#import <UIKit/UIKit.h>
#import "IPCWheelControlView.h"
#import "IPCClassicView.h"
#import "IPCWheelInputController.h"

@class IPCMenuScreen;
@class IPCMenuBuilder;
@class IPCAudioController;
@class IPCBrightnessView;

@protocol IPCClassicRootDelegate <NSObject>
- (void)classicRootDidRequestExit:(id)controller;
@optional
// ClassicTouch Shell actions. The root only calls these when the delegate
// implements them, so the ClassicTouch overlay keeps its existing exit behaviour.
- (void)classicRootDidRequestRestart:(id)controller;
- (void)classicRootDidRequestExitToStock:(id)controller;
- (void)classicRootDidRequestReboot:(id)controller;
- (void)classicRootDidRequestPowerOff:(id)controller;
- (void)classicRootDidRequestReturnToShell:(id)controller;
@end

@interface IPCClassicRootViewController : UIViewController <IPCWheelControlDelegate, IPCClassicViewTapDelegate, IPCWheelInputDelegate> {
    id<IPCClassicRootDelegate> _exitDelegate;
    BOOL _standalone;
    IPCClassicView *_viewport;
    IPCWheelControlView *_wheel;
    IPCWheelInputController *_wheelInput;
    IPCBrightnessView *_brightnessView;
    NSInteger _cfDirection;
    CGFloat _cfArcAccum;
    NSTimeInterval _cfLastStepTime;
    IPCAudioController *_audio;
    IPCMenuBuilder *_menuBuilder;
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
