// Persisted user settings. Reads ipc.* from the ClassicTouch preference plist
// first, then the shell's NSUserDefaults, then documented defaults. Callers
// should use the cycle*/save methods so the plist and defaults stay in sync.
#import <Foundation/Foundation.h>

typedef enum {
    IPCWheelSizeSmall = 0,
    IPCWheelSizeMedium = 1,
    IPCWheelSizeLarge = 2
} IPCWheelSize;

typedef enum {
    IPCWheelSensitivityVeryLow = 0,
    IPCWheelSensitivityLow,
    IPCWheelSensitivityMedium,
    IPCWheelSensitivityHigh
} IPCWheelSensitivity;

typedef enum {
    IPCCoverFlowOriginal = 0,
    IPCCoverFlowBig = 1
} IPCCoverFlowAppearance;

@interface IPCSettings : NSObject
+ (IPCSettings *)shared;

@property (nonatomic, assign) IPCWheelSize wheelSize;
@property (nonatomic, assign) IPCWheelSensitivity wheelSensitivity;
@property (nonatomic, assign) IPCCoverFlowAppearance coverFlowAppearance;
@property (nonatomic, assign) BOOL clickSoundEnabled;
@property (nonatomic, assign) BOOL vibrateEnabled;
@property (nonatomic, assign) BOOL splitScreenEnabled;
@property (nonatomic, assign) BOOL touchScreenEnabled;
// Seconds of inactivity before the ClassicTouch Shell dims and blanks the screen.
// 0 disables standby.
@property (nonatomic, assign) NSInteger standbySeconds;
// User backlight level, 0.05-1.0.
@property (nonatomic, assign) float brightness;

- (void)load;
- (void)save;
- (NSString *)wheelSizeTitle;
- (NSString *)wheelSensitivityTitle;
- (NSString *)coverFlowTitle;
- (NSString *)standbyTitle;
- (NSString *)brightnessTitle;
- (void)cycleWheelSize;
- (void)cycleWheelSensitivity;
- (void)cycleCoverFlow;
- (void)cycleStandby;
- (void)resetSettings;

@end
