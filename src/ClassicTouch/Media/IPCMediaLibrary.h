// Library access. Prefers MPMediaQuery on iOS 4+; on iPhone OS 3.1.3 it scans
// iTunes_Control/Music, reads ID3v2 tags and extracts APIC artwork. Returns
// IPCMediaItem objects; UI code never touches the filesystem directly.
#import <Foundation/Foundation.h>

@class UIImage;

@interface IPCMediaLibrary : NSObject
+ (BOOL)isSupported;
+ (NSArray *)songs;
+ (NSArray *)artists;
+ (NSArray *)albums;
+ (NSArray *)playlists;
+ (NSArray *)group:(NSArray *)songs by:(NSString *)key;
+ (NSURL *)fileURLForMediaItem:(id)item;
// Decodes embedded ID3/APIC artwork. Must be called on the main thread: UIKit
// image decoding from SpringBoard's background scan can deadlock.
+ (UIImage *)artworkForFileAtPath:(NSString *)path;
@end
