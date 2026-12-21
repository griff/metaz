#import <Cocoa/Cocoa.h>
#import "MZSubtitleEditor.h"
#import <MetaZKit/MZSubtitleFile.h>

// Use a KVO-compatible file selection without loading unrelated app controllers.
@interface SubtitleTestSelection : NSObject
@property(nonatomic, copy) NSString *loadedFileName;
@property(nonatomic, copy) NSDictionary *subtitleEdits;
@end
@implementation SubtitleTestSelection
@end
@interface SubtitleTestFiles : NSObject
@property(nonatomic, copy) NSArray *selectedObjects;
@end
@implementation SubtitleTestFiles
@end

static void check(BOOL condition, NSString *message) {
    if(!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
static void waitFor(BOOL (^ready)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];
    while(!ready() && deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    check(ready(),@"asynchronous subtitle loading completed");
}
static void chooseMode(NSPopUpButton *popup, MZSubtitleForcedMode mode) {
    [popup selectItemAtIndex:mode];
    [popup sendAction:popup.action to:popup.target];
}
static NSData *word(uint32_t v) { v=CFSwapInt32HostToBig(v); return [NSData dataWithBytes:&v length:4]; }
static NSData *join(NSArray *parts) { NSMutableData *d=[NSMutableData data]; for(NSData *part in parts) [d appendData:part]; return d; }
static NSData *box(NSString *name, NSData *payload) {
    return join(@[word((uint32_t)payload.length+8),[name dataUsingEncoding:NSASCIIStringEncoding],payload]);
}
static NSData *trackFixture(NSString *format, uint32_t trackID, NSString *label, uint32_t flags) {
    NSMutableData *tk=[NSMutableData dataWithLength:84];
    [tk replaceBytesInRange:NSMakeRange(12,4) withBytes:word(trackID).bytes];
    NSMutableData *md=[NSMutableData dataWithLength:22];
    uint16_t language=CFSwapInt16HostToBig((5<<10)|(14<<5)|7);
    [md replaceBytesInRange:NSMakeRange(20,2) withBytes:&language];
    NSString *handler=[format isEqual:@"mp4a"] ? @"soun" : @"subt";
    NSData *hdlr=box(@"hdlr",join(@[word(0),word(0),[handler dataUsingEncoding:NSASCIIStringEncoding]]));
    NSMutableData *payload=[NSMutableData dataWithLength:30];
    [payload replaceBytesInRange:NSMakeRange(8,4) withBytes:word(flags).bytes];
    NSData *entry=box(format,payload);
    NSData *stsd=box(@"stsd",join(@[word(0),word(1),entry]));
    NSData *name=box(@"udta",box(@"name",[label dataUsingEncoding:NSUTF8StringEncoding]));
    return box(@"trak",join(@[box(@"tkhd",tk),box(@"mdia",join(@[box(@"mdhd",md),hdlr,box(@"minf",box(@"stbl",stsd))])),name]));
}
static NSData *fixture(NSString *format) {
    NSData *first=trackFixture(format,7,@"English (SDH)",0);
    if([format isEqual:@"tx3g"])
        return box(@"moov",join(@[first,trackFixture(format,8,@"English (Forced)",0xC0000000),trackFixture(@"mp4a",10,@"English audio",0)]));
    return box(@"moov",first);
}
int main(void) { @autoreleasepool {
    __weak MZSubtitleEditor *releasedEditor;
    @autoreleasepool {
    [NSApplication sharedApplication];
    NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    SubtitleTestSelection *text=[[SubtitleTestSelection alloc] init];
    text.loadedFileName=[dir stringByAppendingPathComponent:@"text.mp4"];
    [fixture(@"tx3g") writeToFile:text.loadedFileName atomically:YES];
    SubtitleTestSelection *unsupported=[[SubtitleTestSelection alloc] init];
    unsupported.loadedFileName=[dir stringByAppendingPathComponent:@"unsupported.mp4"];
    [fixture(@"wvtt") writeToFile:unsupported.loadedFileName atomically:YES];
    SubtitleTestSelection *invalid=[[SubtitleTestSelection alloc] init];
    invalid.loadedFileName=[dir stringByAppendingPathComponent:@"invalid.mp4"];
    [[NSData data] writeToFile:invalid.loadedFileName atomically:YES];
    SubtitleTestFiles *files=[[SubtitleTestFiles alloc] init]; files.selectedObjects=@[text];
    NSTabView *tabs=[[NSTabView alloc] initWithFrame:NSMakeRect(0,0,1000,500)];
    MZSubtitleEditor *editor=[[MZSubtitleEditor alloc] initWithTabView:tabs filesController:(FilesArrayController *)files];
    NSTableView *table=[editor valueForKey:@"table"];
    NSButton *save=[editor valueForKey:@"save"];
    NSTextField *status=[editor valueForKey:@"status"];
    waitFor(^BOOL{ return table.numberOfRows==2 && save.enabled; });
    check([status.stringValue containsString:@"text.mp4"],@"initial selection loads automatically");
    MZSubtitleFile *model=[editor valueForKey:@"file"];
    NSPopUpButton *forcedControl=[editor valueForKey:@"forcedMode"];
    NSTextField *trackStatus=[editor valueForKey:@"trackStatus"];
    check(forcedControl.enabled && table.selectedRow==0,@"first subtitle automatically selected for editing");
    check([[editor tableView:table objectValueForTableColumn:[table tableColumnWithIdentifier:@"name"] row:0] isEqual:@"English (SDH)"],@"track name is displayed");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    check(forcedControl.indexOfSelectedItem==MZSubtitleForcedAll,@"existing forced flag displayed when selecting another subtitle");
    chooseMode(forcedControl,MZSubtitleForcedNone);
    check(!((MZSubtitleTrack *)model.tracks[1]).forced && !((MZSubtitleTrack *)model.tracks[0]).forced,@"clearing forced affects only the selected track");
    chooseMode(forcedControl,MZSubtitleForcedAll);
    check(((MZSubtitleTrack *)model.tracks[1]).forced,@"visible forced control sets the selected track");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    chooseMode(forcedControl,MZSubtitleForcedAll);
    [tabs setFrameSize:NSMakeSize(390,500)]; [tabs layoutSubtreeIfNeeded];
    NSView *view=[editor valueForKey:@"view"];
    check(NSContainsRect(view.bounds,forcedControl.frame),@"forced control fits inside a narrow tab");
    check(NSContainsRect(view.bounds,save.frame),@"save button fits inside a narrow tab");
    check([table.tableColumns[0].identifier isEqual:@"forced"],@"forced checkbox is the first table column");
    files.selectedObjects=@[text];
    check(((MZSubtitleTrack *)model.tracks[0]).forced,@"same selection preserves unsaved subtitle changes");
    chooseMode(forcedControl,MZSubtitleForcedSome); // Regular track should not force every sample.
    NSPopUpButton *companion=[editor valueForKey:@"companion"];
    NSButton *configure=[editor valueForKey:@"configurePair"];
    for(NSMenuItem *item in companion.itemArray) if([item.representedObject unsignedIntValue]==8) [companion selectItem:item];
    [editor performSelector:@selector(companionChanged:) withObject:companion];
    check(!save.enabled && configure.enabled,@"invalid group blocks saving a newly selected companion");
    [configure performClick:nil];
    check(save.enabled && [trackStatus.stringValue containsString:@"Pair valid"],@"Configure Pair fixes the pair and enables saving");
    MZSubtitleTrack *regular=model.tracks[0], *target=model.tracks[1];
    check(regular.forcedCompanionTrackID==target.trackID && !regular.forced && target.forced && regular.forcedMode==MZSubtitleForcedSome && regular.enabled && !target.enabled,@"pair role controls configured");
    NSPopUpButton *defaults=[editor valueForKey:@"audioDefaults"];
    NSMenu *choices=defaults.lastItem.submenu;
    NSMenuItem *audioTarget=[choices itemWithTag:target.trackID];
    check(defaults.enabled && audioTarget.enabled,@"audio default is selectable");
    [choices performActionForItemAtIndex:[choices indexOfItem:audioTarget]];
    check(model.audioTracks[0].followsTrackID==target.trackID && [defaults.lastItem.submenu itemWithTag:target.trackID].state==NSControlStateValueOn,@"audio menu assigns and displays the default");
    NSTextField *language=[editor valueForKey:@"language"], *group=[editor valueForKey:@"group"], *tag=[editor valueForKey:@"extendedLanguage"];
    language.stringValue=@"fra";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:language]];
    check(!save.enabled && [trackStatus.stringValue containsString:@"language codes"],@"language mismatch is explained and blocks save");
    [configure performClick:nil]; check(save.enabled && [target.language isEqual:@"fra"],@"Configure Pair matches language");
    tag.stringValue=@"fr-FR";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:tag]];
    check(!save.enabled && [trackStatus.stringValue containsString:@"language tags"],@"extended language mismatch blocks save");
    [configure performClick:nil]; check(save.enabled && [target.extendedLanguage isEqual:@"fr-FR"],@"Configure Pair matches extended language");
    group.stringValue=@"32768";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:group]];
    check(!save.enabled && [trackStatus.stringValue containsString:@"32767"],@"out-of-range group input blocks save");
    group.stringValue=[NSString stringWithFormat:@"%d",regular.alternateGroup];
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:group]];
    check(save.enabled,@"correcting group input restores save");
    [tabs layoutSubtreeIfNeeded];
    check(NSContainsRect(view.bounds,companion.frame) && NSContainsRect(view.bounds,configure.frame),@"pair controls visible in narrow tab");
    NSURL *paired=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"paired.mp4"]]; NSError *pairError=nil;
    check([model saveCopyToURL:paired error:&pairError],pairError.description);
    SubtitleTestSelection *pairedSelection=[[SubtitleTestSelection alloc] init]; pairedSelection.loadedFileName=paired.path;
    files.selectedObjects=@[pairedSelection];
    waitFor(^BOOL{ return save.enabled && [status.stringValue containsString:@"paired.mp4"]; });
    check([companion.selectedItem.representedObject unsignedIntValue]==8 && [trackStatus.stringValue containsString:@"Pair valid"],@"existing companion selected automatically after reload");
    choices=defaults.lastItem.submenu;
    check([choices itemWithTag:8].state==NSControlStateValueOn,@"existing audio default selected after reload");
    [choices performActionForItemAtIndex:0];
    check(((MZSubtitleFile *)[editor valueForKey:@"file"]).audioTracks[0].followsTrackID==0,@"None removes audio default");
    [companion selectItemAtIndex:0]; [editor performSelector:@selector(companionChanged:) withObject:companion];
    check(((MZSubtitleTrack *)((MZSubtitleFile *)[editor valueForKey:@"file"]).tracks[0]).forcedCompanionTrackID==0,@"None removes companion association");
    files.selectedObjects=@[unsupported];
    check(table.numberOfRows==0 && !save.enabled,@"previous video's rows clear while loading");
    waitFor(^BOOL{ return table.numberOfRows==1; });
    check(!save.enabled && [status.stringValue containsString:@"1 unsupported"],@"unsupported-only selection is read-only");
    NSTableColumn *forced=[table tableColumnWithIdentifier:@"forced"];
    check(![editor tableView:table shouldEditTableColumn:forced row:0],@"unsupported checkbox cannot be edited");
    check(!forcedControl.enabled && [trackStatus.stringValue containsString:@"tx3g"],@"unsupported selection explains editing restriction beside disabled control");
    files.selectedObjects=@[text]; files.selectedObjects=@[unsupported]; files.selectedObjects=@[];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    check(table.numberOfRows==0 && !save.enabled,@"deselection invalidates pending loads");
    files.selectedObjects=@[text,unsupported];
    check(table.numberOfRows==0 && [status.stringValue containsString:@"Select one video"],@"multiple selection clears stale subtitles");
    for(NSUInteger i=0;i<10;i++) { files.selectedObjects=@[text]; files.selectedObjects=@[unsupported]; }
    waitFor(^BOOL{ return table.numberOfRows==1; });
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    check([status.stringValue containsString:@"unsupported.mp4"] && !save.enabled,@"rapid selection keeps the latest video");
    files.selectedObjects=@[invalid];
    waitFor(^BOOL{ return [status.stringValue containsString:@"No MP4 movie metadata"]; });
    check(table.numberOfRows==0 && !save.enabled,@"load failures show inline and clear stale rows");
    releasedEditor=editor;
    editor=nil;
    files.selectedObjects=@[]; // Observer must have been removed safely.
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    }
    check(releasedEditor==nil,@"ARC releases the editor after pending loads and autoreleases finish");
    puts("Subtitle editor tests passed (automatic selection, unsupported rows, rapid selection, deselection, inline errors).");
} return 0; }
