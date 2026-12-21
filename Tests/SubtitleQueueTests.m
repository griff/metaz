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

static void check(BOOL ok, NSString *message) {
    if(!ok) { NSLog(@"FAIL: %@",message); exit(1); }
}

int main(int argc,const char **argv) { @autoreleasepool {
    if(argc!=3) return 2;
    [NSApplication sharedApplication];
    NSFileManager *manager=[NSFileManager defaultManager];
    NSString *input=[NSString stringWithUTF8String:argv[1]];
    NSString *directory=[NSString stringWithUTF8String:argv[2]];
    NSError *error=nil;
    check([manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&error],error.description);
    NSString *pluginPath=[manager.currentDirectoryPath stringByAppendingPathComponent:@"build/Release/AtomicParsley.mzdataprovider"];
    NSBundle *bundle=[NSBundle bundleWithPath:pluginPath];
    MZDataProviderPlugin *provider=[[bundle.principalClass alloc] init];
    check(provider!=nil,@"load built AtomicParsley provider");
    TestWriteQueue *queue=[[TestWriteQueue alloc] init];
    NSArrayController *files=[[NSArrayController alloc] init];
    NSTabView *tabs=[[NSTabView alloc] initWithFrame:NSMakeRect(0,0,600,500)];
    MZSubtitleEditor *editor=[[MZSubtitleEditor alloc] initWithTabView:tabs filesController:(id)files];
    for(NSString *name in @[@"subtitles.mp4",@"tagged.mp4"]) {
        NSString *path=[directory stringByAppendingPathComponent:name];
        check([manager copyItemAtPath:input toPath:path error:&error],error.description);
        MetaLoaded *loaded=[MetaLoaded metaWithOwner:provider filename:path dictionary:@{MZFileNameTagIdent:name}];
        MetaEdits *entry=[MetaEdits editsWithProvider:loaded];
        BOOL tagged=[name isEqual:@"tagged.mp4"];
        if(tagged) [entry setValue:@"Subtitle queue test" forKey:MZTitleTagIdent];
        [files addObject:entry]; [files setSelectedObjects:@[entry]];
        NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:10];
        MZSubtitleFile *file=nil;
        while(![(file=[editor valueForKey:@"file"]).url.path isEqual:path] && deadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        check(file.tracks.count==2,@"loaded two subtitles");
        uint32_t fullID=[(MZSubtitleTrack *)file.tracks[0] trackID], forcedID=[(MZSubtitleTrack *)file.tracks[1] trackID];
        NSPopUpButton *companions=[editor valueForKey:@"companion"];
        for(NSMenuItem *choice in companions.itemArray)
            if([choice.representedObject unsignedIntValue]==forcedID) [companions selectItem:choice];
        [companions sendAction:companions.action to:companions.target];
        [[editor valueForKey:@"configurePair"] performClick:nil];
        check(entry.changed && entry.subtitleEdits.count,@"Configure Pair stages changes on the file-list entry");
        MetaEdits *decoded=[NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:entry]];
        check([decoded.subtitleEdits isEqual:entry.subtitleEdits],@"pending track IDs and settings survive a queue archive");
        [queue addQueueItems:@[entry]];
        [files removeObject:entry];
        [queue start];
        deadline=[NSDate dateWithTimeIntervalSinceNow:180];
        while(queue.started && deadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        MZWriteQueueStatus *job=queue.queueItems.lastObject;
        check(job.completed,job.status);
        NSURL *url=[NSURL fileURLWithPath:path];
        AVURLAsset *asset=[AVURLAsset URLAssetWithURL:url options:nil];
        AVAssetTrack *regular=[asset trackWithTrackID:fullID];
        AVAssetTrack *companion=[regular associatedTracksOfType:AVTrackAssociationTypeForcedSubtitlesOnly].firstObject;
        check(companion.trackID==forcedID && [companion hasMediaCharacteristic:AVMediaCharacteristicContainsOnlyForcedSubtitles],@"queued file has regular → forced association and forced flags");
        if(tagged) {
            NSArray *titles=[AVMetadataItem metadataItemsFromArray:asset.commonMetadata withKey:AVMetadataCommonKeyTitle keySpace:AVMetadataKeySpaceCommon];
            check([[titles.firstObject stringValue] isEqual:@"Subtitle queue test"],@"same write published the title");
        }
    }
    puts("Subtitle write queue passed (editor, queue archive, subtitle-only write, combined metadata write, AVFoundation readback).");
} return 0; }
