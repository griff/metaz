#import "SubtitleTestCase.h"
#import <AVFoundation/AVFoundation.h>

@implementation SubtitleTestCase

- (void)setUp {
    [super setUp];
    self.continueAfterFailure=NO;
    dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSError *error=nil;
    XCTAssertTrue([[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error],@"%@",error);
    source=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"source.mp4"]];
}

- (void)tearDown {
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    [super tearDown];
}

- (NSURL *)copySample:(NSString *)name {
    NSURL *sample=[[NSBundle bundleForClass:SubtitleTestCase.class] URLForResource:name withExtension:@"mp4"];
    XCTAssertNotNil(sample,@"%@",name);
    NSURL *copy=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:sample.lastPathComponent]];
    NSError *error=nil;
    XCTAssertTrue([[NSFileManager defaultManager] copyItemAtURL:sample toURL:copy error:&error],@"%@",error);
    return copy;
}

// One entry per sample buffer, in reading order.
- (NSArray *)samplesOfTrack:(AVAssetTrack *)track {
    NSError *error=nil;
    AVAssetReader *reader=[AVAssetReader assetReaderWithAsset:track.asset error:&error];
    XCTAssertNotNil(reader,@"%@",error);
    AVAssetReaderTrackOutput *output=[AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:nil];
    [reader addOutput:output];
    XCTAssertTrue([reader startReading],@"%@",reader.error);
    NSMutableArray *samples=[NSMutableArray array];
    CMSampleBufferRef buffer;
    while((buffer=[output copyNextSampleBuffer])) {
        CMBlockBufferRef block=CMSampleBufferGetDataBuffer(buffer);
        NSMutableData *data=[NSMutableData dataWithLength:block ? CMBlockBufferGetDataLength(block) : 0];
        if(data.length) CMBlockBufferCopyDataBytes(block,0,data.length,data.mutableBytes);
        [samples addObject:@[
            data,
            CFBridgingRelease(CMTimeCopyDescription(NULL,CMSampleBufferGetPresentationTimeStamp(buffer))),
            CFBridgingRelease(CMTimeCopyDescription(NULL,CMSampleBufferGetDecodeTimeStamp(buffer))),
            CFBridgingRelease(CMTimeCopyDescription(NULL,CMSampleBufferGetDuration(buffer)))
        ]];
        CFRelease(buffer);
    }
    XCTAssertEqual(reader.status,AVAssetReaderStatusCompleted,@"%@",reader.error);
    return samples;
}

- (void)assertMediaIn:(NSURL *)url isSameAsIn:(NSURL *)original {
    AVURLAsset *before=[AVURLAsset URLAssetWithURL:original options:nil], *after=[AVURLAsset URLAssetWithURL:url options:nil];
    XCTAssertGreaterThan(before.tracks.count,0);
    XCTAssertEqual(before.tracks.count,after.tracks.count);
    for(AVAssetTrack *track in before.tracks) {
        NSArray *samples=[self samplesOfTrack:track];
        XCTAssertGreaterThan(samples.count,0);
        XCTAssertEqualObjects(samples,[self samplesOfTrack:[after trackWithTrackID:track.trackID]],@"samples of track %d are unchanged",track.trackID);
    }
}

@end
