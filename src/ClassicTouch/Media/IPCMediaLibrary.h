#import <Foundation/Foundation.h>

// On-device diagnostics. Writes to /tmp/classictouch-library.log only when the
// release debug flag exists (/var/mobile/Library/ClassicTouch/debug).
void IPCLibraryLog(NSString *message);

@interface IPCMediaLibrary : NSObject
+ (BOOL)isSupported;
+ (NSArray *)songs;
+ (NSArray *)artists;
+ (NSArray *)albums;
+ (NSArray *)playlists;
+ (NSArray *)group:(NSArray *)songs by:(NSString *)key;
+ (NSURL *)fileURLForMediaItem:(id)item;
@end
