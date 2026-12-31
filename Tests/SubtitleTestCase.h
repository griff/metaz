#import <XCTest/XCTest.h>
#import <MetaZKit/MZSubtitleFile.h>

// Building blocks for small MP4 files.
static inline NSData *word(uint32_t v) { v=CFSwapInt32HostToBig(v); return [NSData dataWithBytes:&v length:4]; }
static inline NSData *join(NSArray *parts) { NSMutableData *d=[NSMutableData data]; for(NSData *part in parts) [d appendData:part]; return d; }
static inline NSData *box(NSString *type, NSData *body) { return join(@[word((uint32_t)body.length+8),[type dataUsingEncoding:NSASCIIStringEncoding],body]); }

@interface SubtitleTestCase : XCTestCase {
    NSString *dir;  // Removed after each test.
    NSURL *source;  // For a file in dir.
}
// Copies a video from Tests/Samples to dir.
- (NSURL *)copySample:(NSString *)name;
// Compares every sample's data and time, in all tracks.
- (void)assertMediaIn:(NSURL *)url isSameAsIn:(NSURL *)original;
@end
