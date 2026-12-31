#import "SubtitleTestCase.h"
#import <AVFoundation/AVFoundation.h>
#import <MetaZKit/MetaZKit.h>
#import "MZSubtitleEditor.h"
#import "MZWriteQueue.h"
#import "MZWriteQueueStatus.h"

// The document loader is used when returning a canceled item to the app.
@interface MZMetaLoader : NSObject @end
@implementation MZMetaLoader @end

// Run the production editor, provider and queue without touching the user's saved queue.
@interface TestWriteQueue : MZWriteQueue
@end
@implementation TestWriteQueue
- (BOOL)saveQueueWithError:(NSError **)error { return YES; }
@end

@interface SubtitleQueueTests : SubtitleTestCase
@end

@implementation SubtitleQueueTests

- (void)testWritingFromTheQueue {
    NSFileManager *manager=[NSFileManager defaultManager];
    NSString *input=[self copySample:@"subtitles-movie-box-front"].path;
    NSError *error=nil;
    // The plug-in is built next to the test bundle.
    NSString *products=[[NSBundle bundleForClass:self.class].bundlePath stringByDeletingLastPathComponent];
    NSString *pluginPath=[products stringByAppendingPathComponent:@"AtomicParsley.mzdataprovider"];
    NSBundle *bundle=[NSBundle bundleWithPath:pluginPath];
    MZDataProviderPlugin *provider=[[bundle.principalClass alloc] init];
    XCTAssertTrue(provider!=nil,@"load built AtomicParsley provider");
    TestWriteQueue *queue=[[TestWriteQueue alloc] init];
    NSArrayController *files=[[NSArrayController alloc] init];
    NSTabView *tabs=[[NSTabView alloc] initWithFrame:NSMakeRect(0,0,600,500)];
    MZSubtitleEditor *editor=[[MZSubtitleEditor alloc] initWithTabView:tabs filesController:(id)files];
    for(NSString *name in @[@"subtitles.mp4",@"tagged.mp4",@"retried.mp4"]) {
        NSString *path=[dir stringByAppendingPathComponent:name];
        XCTAssertTrue([manager copyItemAtPath:input toPath:path error:&error],@"%@",error);
        MetaLoaded *loaded=[MetaLoaded metaWithOwner:provider filename:path dictionary:@{MZFileNameTagIdent:name}];
        MetaEdits *entry=[MetaEdits editsWithProvider:loaded];
        BOOL tagged=[name isEqual:@"tagged.mp4"];
        if(tagged) [entry setValue:@"Subtitle queue test" forKey:MZTitleTagIdent];
        [files addObject:entry]; [files setSelectedObjects:@[entry]];
        NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:10];
        MZSubtitleFile *file=nil;
        while(![(file=[editor valueForKey:@"file"]).url.path isEqual:path] && deadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        XCTAssertTrue(file.tracks.count==2,@"loaded two subtitles");
        uint32_t fullID=[(MZSubtitleTrack *)file.tracks[0] trackID], forcedID=[(MZSubtitleTrack *)file.tracks[1] trackID];
        NSPopUpButton *companions=[editor valueForKey:@"companion"];
        for(NSMenuItem *choice in companions.itemArray)
            if([choice.representedObject unsignedIntValue]==forcedID) [companions selectItem:choice];
        [companions sendAction:companions.action to:companions.target];
        [[editor valueForKey:@"configurePair"] performClick:nil];
        XCTAssertTrue(entry.changed && entry.subtitleEdits.count,@"Configure Pair stages changes on the file-list entry");
        MetaEdits *decoded=[NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:entry]];
        XCTAssertTrue([decoded.subtitleEdits isEqual:entry.subtitleEdits],@"pending track IDs and settings survive a queue archive");
        if([name isEqual:@"retried.mp4"]) // Left behind when an earlier write couldn't be moved into place.
            XCTAssertTrue([manager copyItemAtPath:input toPath:entry.savedTempFileName error:&error],@"%@",error);
        [queue addQueueItems:@[entry]];
        [files removeObject:entry];
        [queue start];
        deadline=[NSDate dateWithTimeIntervalSinceNow:180];
        while(queue.started && deadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        MZWriteQueueStatus *job=queue.queueItems.lastObject;
        XCTAssertTrue(job.completed,@"%@",job.status);
        NSURL *url=[NSURL fileURLWithPath:path];
        AVURLAsset *asset=[AVURLAsset URLAssetWithURL:url options:nil];
        AVAssetTrack *regular=[asset trackWithTrackID:fullID];
        AVAssetTrack *companion=[regular associatedTracksOfType:AVTrackAssociationTypeForcedSubtitlesOnly].firstObject;
        XCTAssertTrue(companion.trackID==forcedID && [companion hasMediaCharacteristic:AVMediaCharacteristicContainsOnlyForcedSubtitles],@"queued file has regular → forced association and forced flags");
        if(tagged) {
            NSArray *titles=[AVMetadataItem metadataItemsFromArray:asset.commonMetadata withKey:AVMetadataCommonKeyTitle keySpace:AVMetadataKeySpaceCommon];
            XCTAssertTrue([[titles.firstObject stringValue] isEqual:@"Subtitle queue test"],@"same write published the title");
        }
    }
}

@end
