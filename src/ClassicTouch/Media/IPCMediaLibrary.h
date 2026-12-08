#import <Foundation/Foundation.h>

// Temporary on-device diagnostic; writes to /tmp/classictouch-library.log.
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
