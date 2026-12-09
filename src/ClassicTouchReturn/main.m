#import <UIKit/UIKit.h>
#import "IPCReturnAppDelegate.h"

int main(int argc, char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int result = UIApplicationMain(argc, argv, nil, @"IPCReturnAppDelegate");
    [pool release];
    return result;
}
