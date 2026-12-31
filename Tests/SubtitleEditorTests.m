#import "SubtitleTestCase.h"
#import "MZSubtitleEditor.h"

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

static void chooseMode(NSPopUpButton *popup, MZSubtitleForcedMode mode) {
    [popup selectItemAtIndex:mode];
    [popup sendAction:popup.action to:popup.target];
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

@interface SubtitleEditorTests : SubtitleTestCase
@end

@implementation SubtitleEditorTests

- (void)waitFor:(BOOL (^)(void))ready {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:10];
    while(!ready() && deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    XCTAssertTrue(ready(),@"asynchronous subtitle loading completed");
}

- (void)testEditing {
    __weak MZSubtitleEditor *releasedEditor;
    @autoreleasepool {
    [NSApplication sharedApplication];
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
    [self waitFor:^BOOL{ return table.numberOfRows==2 && save.enabled; }];
    XCTAssertTrue([status.stringValue containsString:@"text.mp4"],@"initial selection loads automatically");
    MZSubtitleFile *model=[editor valueForKey:@"file"];
    NSPopUpButton *forcedControl=[editor valueForKey:@"forcedMode"];
    NSTextField *trackStatus=[editor valueForKey:@"trackStatus"];
    XCTAssertTrue(forcedControl.enabled && table.selectedRow==0,@"first subtitle automatically selected for editing");
    XCTAssertTrue([[editor tableView:table objectValueForTableColumn:[table tableColumnWithIdentifier:@"name"] row:0] isEqual:@"English (SDH)"],@"track name is displayed");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    XCTAssertTrue(forcedControl.indexOfSelectedItem==MZSubtitleForcedAll,@"existing forced flag displayed when selecting another subtitle");
    chooseMode(forcedControl,MZSubtitleForcedNone);
    XCTAssertTrue(!((MZSubtitleTrack *)model.tracks[1]).forced && !((MZSubtitleTrack *)model.tracks[0]).forced,@"clearing forced affects only the selected track");
    chooseMode(forcedControl,MZSubtitleForcedAll);
    XCTAssertTrue(((MZSubtitleTrack *)model.tracks[1]).forced,@"visible forced control sets the selected track");
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    chooseMode(forcedControl,MZSubtitleForcedAll);
    [tabs setFrameSize:NSMakeSize(390,500)]; [tabs layoutSubtreeIfNeeded];
    NSView *view=[editor valueForKey:@"view"];
    XCTAssertTrue(NSContainsRect(view.bounds,forcedControl.frame),@"forced control fits inside a narrow tab");
    XCTAssertTrue(NSContainsRect(view.bounds,save.frame),@"save button fits inside a narrow tab");
    XCTAssertTrue([table.tableColumns[0].identifier isEqual:@"forced"],@"forced checkbox is the first table column");
    files.selectedObjects=@[text];
    XCTAssertTrue(((MZSubtitleTrack *)model.tracks[0]).forced,@"same selection preserves unsaved subtitle changes");
    chooseMode(forcedControl,MZSubtitleForcedSome); // Regular track should not force every sample.
    NSPopUpButton *companion=[editor valueForKey:@"companion"];
    NSButton *configure=[editor valueForKey:@"configurePair"];
    for(NSMenuItem *item in companion.itemArray) if([item.representedObject unsignedIntValue]==8) [companion selectItem:item];
    [companion sendAction:companion.action to:companion.target];
    XCTAssertTrue(!save.enabled && configure.enabled,@"invalid group blocks saving a newly selected companion");
    [configure performClick:nil];
    XCTAssertTrue(save.enabled && [trackStatus.stringValue containsString:@"Pair valid"],@"Configure Pair fixes the pair and enables saving");
    MZSubtitleTrack *regular=model.tracks[0], *target=model.tracks[1];
    XCTAssertTrue(regular.forcedCompanionTrackID==target.trackID && !regular.forced && target.forced && regular.forcedMode==MZSubtitleForcedSome && regular.enabled && !target.enabled,@"pair role controls configured");
    NSPopUpButton *defaults=[editor valueForKey:@"audioDefaults"];
    NSMenu *choices=defaults.lastItem.submenu;
    NSMenuItem *audioTarget=[choices itemWithTag:target.trackID];
    XCTAssertTrue(defaults.enabled && audioTarget.enabled,@"audio default is selectable");
    [choices performActionForItemAtIndex:[choices indexOfItem:audioTarget]];
    XCTAssertTrue(model.audioTracks[0].followsTrackID==target.trackID && [defaults.lastItem.submenu itemWithTag:target.trackID].state==NSControlStateValueOn,@"audio menu assigns and displays the default");
    NSTextField *language=[editor valueForKey:@"language"], *group=[editor valueForKey:@"group"], *tag=[editor valueForKey:@"extendedLanguage"];
    language.stringValue=@"fra";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:language]];
    XCTAssertTrue(!save.enabled && [trackStatus.stringValue containsString:@"language codes"],@"language mismatch is explained and blocks save");
    [configure performClick:nil]; XCTAssertTrue(save.enabled && [target.language isEqual:@"fra"],@"Configure Pair matches language");
    tag.stringValue=@"fr-FR";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:tag]];
    XCTAssertTrue(!save.enabled && [trackStatus.stringValue containsString:@"language tags"],@"extended language mismatch blocks save");
    [configure performClick:nil]; XCTAssertTrue(save.enabled && [target.extendedLanguage isEqual:@"fr-FR"],@"Configure Pair matches extended language");
    group.stringValue=@"32768";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:group]];
    XCTAssertTrue(!save.enabled && [trackStatus.stringValue containsString:@"32767"],@"out-of-range group input blocks save");
    group.stringValue=[NSString stringWithFormat:@"%d",regular.alternateGroup];
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:group]];
    XCTAssertTrue(save.enabled,@"correcting group input restores save");
    [tabs layoutSubtreeIfNeeded];
    XCTAssertTrue(NSContainsRect(view.bounds,companion.frame) && NSContainsRect(view.bounds,configure.frame),@"pair controls visible in narrow tab");
    NSURL *paired=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"paired.mp4"]]; NSError *pairError=nil;
    XCTAssertTrue([model saveCopyToURL:paired error:&pairError],@"%@",pairError);
    SubtitleTestSelection *pairedSelection=[[SubtitleTestSelection alloc] init]; pairedSelection.loadedFileName=paired.path;
    files.selectedObjects=@[pairedSelection];
    [self waitFor:^BOOL{ return save.enabled && [status.stringValue containsString:@"paired.mp4"]; }];
    XCTAssertTrue([companion.selectedItem.representedObject unsignedIntValue]==8 && [trackStatus.stringValue containsString:@"Pair valid"],@"existing companion selected automatically after reload");
    choices=defaults.lastItem.submenu;
    XCTAssertTrue([choices itemWithTag:8].state==NSControlStateValueOn,@"existing audio default selected after reload");
    [choices performActionForItemAtIndex:0];
    XCTAssertTrue(((MZSubtitleFile *)[editor valueForKey:@"file"]).audioTracks[0].followsTrackID==0,@"None removes audio default");
    [companion selectItemAtIndex:0]; [companion sendAction:companion.action to:companion.target];
    XCTAssertTrue(((MZSubtitleTrack *)((MZSubtitleFile *)[editor valueForKey:@"file"]).tracks[0]).forcedCompanionTrackID==0,@"None removes companion association");
    files.selectedObjects=@[unsupported];
    XCTAssertTrue(table.numberOfRows==0 && !save.enabled,@"previous video's rows clear while loading");
    [self waitFor:^BOOL{ return table.numberOfRows==1; }];
    XCTAssertTrue(!save.enabled && [status.stringValue containsString:@"1 unsupported"],@"unsupported-only selection is read-only");
    NSTableColumn *forced=[table tableColumnWithIdentifier:@"forced"];
    XCTAssertTrue(![editor tableView:table shouldEditTableColumn:forced row:0],@"unsupported checkbox cannot be edited");
    XCTAssertTrue(!forcedControl.enabled && [trackStatus.stringValue containsString:@"tx3g"],@"unsupported selection explains editing restriction beside disabled control");
    files.selectedObjects=@[text]; files.selectedObjects=@[unsupported]; files.selectedObjects=@[];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    XCTAssertTrue(table.numberOfRows==0 && !save.enabled,@"deselection invalidates pending loads");
    files.selectedObjects=@[text,unsupported];
    XCTAssertTrue(table.numberOfRows==0 && [status.stringValue containsString:@"Select one video"],@"multiple selection clears stale subtitles");
    for(NSUInteger i=0;i<10;i++) { files.selectedObjects=@[text]; files.selectedObjects=@[unsupported]; }
    [self waitFor:^BOOL{ return table.numberOfRows==1; }];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    XCTAssertTrue([status.stringValue containsString:@"unsupported.mp4"] && !save.enabled,@"rapid selection keeps the latest video");
    files.selectedObjects=@[invalid];
    [self waitFor:^BOOL{ return [status.stringValue containsString:@"No MP4 movie metadata"]; }];
    XCTAssertTrue(table.numberOfRows==0 && !save.enabled,@"load failures show inline and clear stale rows");
    releasedEditor=editor;
    editor=nil;
    files.selectedObjects=@[]; // Observer must have been removed safely.
    }
    XCTAssertTrue(releasedEditor==nil,@"ARC releases the editor after pending loads and autoreleases finish");
}

- (void)testReplacedInvalidGroupDoesNotBlockWriting {
    SubtitleTestSelection *text=[[SubtitleTestSelection alloc] init];
    text.loadedFileName=source.path;
    [fixture(@"tx3g") writeToURL:source atomically:YES];
    SubtitleTestFiles *files=[[SubtitleTestFiles alloc] init]; files.selectedObjects=@[text];
    NSTabView *tabs=[[NSTabView alloc] initWithFrame:NSMakeRect(0,0,1000,500)];
    MZSubtitleEditor *editor=[[MZSubtitleEditor alloc] initWithTabView:tabs filesController:(FilesArrayController *)files];
    NSTableView *table=[editor valueForKey:@"table"];
    [self waitFor:^BOOL{ return table.numberOfRows==2; }];
    NSTextField *group=[editor valueForKey:@"group"];
    group.stringValue=@"32768";
    [editor controlTextDidEndEditing:[NSNotification notificationWithName:NSControlTextDidEndEditingNotification object:group]];
    XCTAssertNotNil(text.subtitleEdits[@"inputError"],@"invalid text blocks writing");
    // Selecting another subtitle replaces the text with a valid group.
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    XCTAssertNil(text.subtitleEdits[@"inputError"]);
}

@end
