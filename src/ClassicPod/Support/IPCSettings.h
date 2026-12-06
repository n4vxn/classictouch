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

- (void)load;
- (void)save;
- (NSString *)wheelSizeTitle;
- (NSString *)wheelSensitivityTitle;
- (NSString *)coverFlowTitle;
- (void)cycleWheelSize;
- (void)cycleWheelSensitivity;
- (void)cycleCoverFlow;
- (void)resetSettings;

@end
