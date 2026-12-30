#import <Cocoa/Cocoa.h>
#import "APWriteManager.h"

@interface ProgressRecorder : NSObject <MZDataWriteDelegate>
@property(nonatomic,retain) NSMutableArray *updates;
@end
@implementation ProgressRecorder
- (id)init { if((self=[super init])) _updates=[NSMutableArray new]; return self; }
- (void)dataProvider:(MZDataProviderPlugin *)provider controller:(id<MZDataController>)controller writeFinishedForEdits:(MetaEdits *)edits percent:(int)percent {
    [_updates addObject:@(percent)];
}
@end
static void check(BOOL condition, NSString *message) {
    if(!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
int main(int argc, const char **argv) { @autoreleasepool {
    [NSApplication sharedApplication];
    CFRunLoopAddCommonMode(CFRunLoopGetMain(), (CFStringRef)NSEventTrackingRunLoopMode);
    ProgressRecorder *recorder=[[ProgressRecorder alloc] init];
    APWriteOperationsController *controller=[APWriteOperationsController controllerWithProvider:nil delegate:recorder edits:nil];
    APMainWriteTask *task=[APMainWriteTask taskWithController:controller pictureFile:nil];
    NSString *output=@"Started writing to movie-2024.mp4.\n Progress: > 0% ---|\r Progress: ===> 16% ---|\r Progress: =====> 63% ---|\r Progress: > 50% ---|\r Progress: > 150% ---|\r Progress: > 100% ---|\r Progress: > 100% ---|\rFinished writing.\n";
    NSData *bytes=[output dataUsingEncoding:NSUTF8StringEncoding];
    // Split every byte, including between digits and the percent sign.
    for(NSUInteger i=0;i<bytes.length;i++) [task consumeProgressData:[bytes subdataWithRange:NSMakeRange(i,1)]];
    check([recorder.updates isEqual:@[@16,@63,@99]],@"chunk boundaries, CR updates, duplicates, regressions, invalid percentages and finalization");
    [recorder.updates removeAllObjects];
    if(argc>1) {
        NSString *directory=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSFileManager *fm=[NSFileManager defaultManager];
        [fm createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *source=[directory stringByAppendingPathComponent:@"source.mp4"], *target=[directory stringByAppendingPathComponent:@"written.mp4"];
        check([fm copyItemAtPath:[NSString stringWithUTF8String:argv[1]] toPath:source error:NULL],@"copy generated test media");
        NSFileHandle *file=[NSFileHandle fileHandleForWritingAtPath:source];
        [file seekToEndOfFile];
        uint32_t size=CFSwapInt32HostToBig(128*1024*1024+8);
        [file writeData:[NSData dataWithBytes:&size length:4]];
        [file writeData:[@"mdat" dataUsingEncoding:NSASCIIStringEncoding]];
        [file truncateFileAtOffset:file.offsetInFile+128*1024*1024]; [file closeFile];
        task=[APMainWriteTask taskWithController:controller pictureFile:nil];
        [task setLaunchPath:[[fm currentDirectoryPath] stringByAppendingPathComponent:@"Plugins/AtomicParsley/resources/AtomicParsley"]];
        [task setArguments:@[source,@"--title",@"Progress test",@"--output",target]];
        [task start];
        NSDate *trackingDeadline=[NSDate dateWithTimeIntervalSinceNow:0.5];
        while(trackingDeadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runMode:NSEventTrackingRunLoopMode beforeDate:trackingDeadline];
        check(recorder.updates.count>0,@"real helper progress arrives while a menu is tracking");
        NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:10];
        while(!task.finished && deadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        check(task.finished && !task.error,@"real helper finishes successfully");
        for(NSNumber *value in recorder.updates) check(value.intValue>0 && value.intValue<100,@"intermediate real helper percentages");
        [fm removeItemAtPath:directory error:NULL];
    }
    puts("Write progress tests passed (split/coalesced output, menu tracking, real helper, finalization).");
} return 0; }
