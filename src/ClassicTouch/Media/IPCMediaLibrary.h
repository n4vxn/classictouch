#import <Foundation/Foundation.h>

@interface IPCMediaLibrary : NSObject
+ (BOOL)isSupported;
+ (NSArray *)songs;
+ (NSArray *)artists;
+ (NSArray *)albums;
+ (NSArray *)playlists;
+ (NSArray *)group:(NSArray *)songs by:(NSString *)key;
+ (NSURL *)fileURLForMediaItem:(id)item;
@end
