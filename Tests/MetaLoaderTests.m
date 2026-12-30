#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import "MZMetaLoader.h"

// Unused scripting/queue dependencies of the loader, without starting the app.
@interface MZWriteQueue : NSObject @end
@implementation MZWriteQueue @end
@interface MZMetaDataDocument : NSObject @end
@implementation MZMetaDataDocument @end

@interface MZMetaLoader (Testing)
- (void)loadedFile:(MZLoadOperation *)operation;
- (void)presentLoadAlert:(NSAlert *)alert completionHandler:(void (^)(NSModalResponse))handler;
@end
static NSModalResponse answerPrompt(NSAlert *alert, SEL selector);
@interface LoaderFixture : MZMetaLoader
- (void)beginBatch:(NSArray *)operations;
- (NSUInteger)pendingCount;
@end
@implementation LoaderFixture
- (void)beginBatch:(NSArray *)operations {
    defaultVideoType=lastSelection=MZUnsetVideoType;
    [loading addObjectsFromArray:operations];
}
- (NSUInteger)pendingCount { return loading.count; }
- (void)presentLoadAlert:(NSAlert *)alert completionHandler:(void (^)(NSModalResponse))handler {
    // Sheets return immediately and deliver a decision in a later run-loop turn.
    [[NSRunLoop mainRunLoop] performBlock:^{ handler(answerPrompt(alert,@selector(runModal))); }];
}
@end

@interface LoadedFixture : NSObject
@property(nonatomic) MZVideoType videoType;
@property(nonatomic,copy) NSString *fileName;
@end
@implementation LoadedFixture
@end
@interface OperationFixture : MZLoadOperation
- (id)initAtIndex:(NSUInteger)position;
- (void)makeUnreadable;
@end
@implementation OperationFixture
- (id)initAtIndex:(NSUInteger)position {
    if((self=[super init])) {
        index=position;
        filePath=[[NSString stringWithFormat:@"Episode %lu.mp4",(unsigned long)position] copy];
        LoadedFixture *metadata=[LoadedFixture new];
        metadata.videoType=MZUnsetVideoType;
        metadata.fileName=filePath;
        edits=(MetaEdits *)metadata;
    }
    return self;
}
- (void)makeUnreadable {
     edits=nil;
    error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil];
}
@end

static LoaderFixture *loader;
static NSArray *batch;
static NSUInteger promptCount, promptDepth, maxPromptDepth;
static BOOL applyToAll, injectCompletions;
static NSInteger response;
static void check(BOOL condition, NSString *message) {
    if(!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
// Simulate completions arriving while runModal pumps its nested event loop.
static NSModalResponse answerPrompt(NSAlert *alert, SEL selector) {
    promptCount++; promptDepth++; maxPromptDepth=MAX(promptDepth,maxPromptDepth);
    if(injectCompletions) {
        injectCompletions=NO;
        for(NSUInteger i=1;i<batch.count;i++) [loader loadedFile:batch[i]];
    }
    [(NSPopUpButton *)alert.accessoryView selectItemWithTag:MZTVShowVideoType];
    alert.suppressionButton.state=applyToAll ? NSControlStateValueOn : NSControlStateValueOff;
    promptDepth--;
    return response;
}
static void runBatch(NSUInteger count, BOOL applyAll, NSInteger answer) {
    [loader removeAllObjects];
    NSMutableArray *operations=[NSMutableArray array];
    for(NSUInteger i=0;i<count;i++) [operations addObject:[[OperationFixture alloc] initAtIndex:i]];
    batch=operations; promptCount=promptDepth=maxPromptDepth=0;
    applyToAll=applyAll; response=answer; injectCompletions=YES;
    [loader beginBatch:batch];
    [loader loadedFile:batch[0]];
    check([[loader valueForKey:@"processingCompletedLoad"] boolValue],@"batch remains serialized while awaiting a sheet decision");
    check(loader.files.count==0,@"file is not inserted before a sheet decision");
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];
    while(loader.pendingCount && deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    check(loader.pendingCount==0,@"all batch completions drained");
    check(maxPromptDepth==1,@"video-type prompts never nest");
    check(promptCount==(applyAll && answer==NSAlertFirstButtonReturn ? 1 : count),@"Apply to all is stored before the next prompt");
    check(loader.files.count==(answer==NSAlertFirstButtonReturn ? count : 0),@"OK loads files; Cancel skips them");
    for(NSUInteger i=0;i<loader.files.count;i++) {
        check(loader.files[i]==((MZLoadOperation *)batch[i]).edits,@"completion order preserved");
        check([loader.files[i] videoType]==MZTVShowVideoType,@"selected type applied to every file");
    }
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    loader=[[LoaderFixture alloc] init];
    Method method=class_getInstanceMethod(NSAlert.class,@selector(runModal));
    IMP original=method_setImplementation(method,(IMP)answerPrompt);
    runBatch(16,YES,NSAlertFirstButtonReturn);
    runBatch(16,NO,NSAlertFirstButtonReturn);
    runBatch(16,YES,NSAlertSecondButtonReturn);

    // An unreadable file must not strand the next completion or loading spinner.
    OperationFixture *bad=[[OperationFixture alloc] initAtIndex:0];
    [bad makeUnreadable];
    OperationFixture *good=[[OperationFixture alloc] initAtIndex:1];
    [(LoadedFixture *)good.edits setVideoType:MZTVShowVideoType];
    [loader beginBatch:@[bad,good]];
    promptCount=0; injectCompletions=NO; response=NSAlertFirstButtonReturn;
    [loader loadedFile:bad]; [loader loadedFile:good];
    NSDate *errorDeadline=[NSDate dateWithTimeIntervalSinceNow:3];
    while(loader.pendingCount && errorDeadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    check(loader.pendingCount==0 && loader.files.count==1 && loader.files[0]==good.edits,@"failed read drains and a known type loads without a type prompt");
    check(promptCount==1,@"only the failed read shows an alert");

    // Read callbacks must return without entering a modal loop on the read/KVO stack.
    [loader removeAllObjects];
    OperationFixture *operation=[[OperationFixture alloc] initAtIndex:0];
    [loader beginBatch:@[operation]];
    promptCount=0; applyToAll=YES; response=NSAlertFirstButtonReturn; injectCompletions=NO;
    [operation dataProvider:nil controller:nil loadedEdits:operation.edits fromFile:operation.filePath error:nil];
    check(promptCount==0 && loader.files.count==0,@"read completion defers UI until the default run loop");
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];
    while(loader.pendingCount && deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    check(promptCount==1 && loader.files.count==1,@"file loads without entering menu tracking mode");
    method_setImplementation(method,original);
    puts("Metadata loader tests passed (16-file batches, serial prompts, Apply to all, Cancel, deferred read completion).");
} return 0; }
