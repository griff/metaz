#import "MZSubtitleEditor.h"
#import <MetaZKit/MZSubtitleFile.h>
#import "FilesArrayController.h"
#import <MetaZKit/MetaEdits.h>

static void *MZSubtitleSelectionContext=&MZSubtitleSelectionContext;

@implementation MZSubtitleEditor {
    FilesArrayController *_files;
    MZSubtitleFile *_file;
    MetaEdits *_edits; // File-list entry written by Write Selected / Write All.
    NSTableView *_table;
    NSTextField *_status;
    NSButton *_save;
    NSPopUpButton *_forcedMode;
    NSPopUpButton *_audioDefaults;
    NSTextField *_trackStatus;
    NSPopUpButton *_companion;
    NSButton *_configurePair;
    NSTextField *_language;
    NSTextField *_group;
    NSTextField *_extendedLanguage;
    NSButton *_enabled;
    NSString *_settingsError;
    NSView *_view;
    NSUInteger _loadGeneration;
    BOOL _saving;
}
- (NSButton *)button:(NSString *)title action:(SEL)action x:(CGFloat)x width:(CGFloat)width {
    NSButton *button=[[NSButton alloc] initWithFrame:NSMakeRect(x,238,width,32)];
    button.title=title; button.bezelStyle=NSBezelStyleRounded; button.target=self; button.action=action;
    button.autoresizingMask=NSViewMinYMargin; [_view addSubview:button]; return button;
}
- (id)initWithTabView:(NSTabView *)tabs filesController:(FilesArrayController *)files {
    self=[super init]; if(!self) return nil;
    _files=files;
    NSTabViewItem *tab=[[NSTabViewItem alloc] initWithIdentifier:@"subtitles"]; tab.label=@"Subtitles";
    NSRect bounds=tabs.contentRect; bounds.origin=NSZeroPoint;
    _view=[[NSView alloc] initWithFrame:NSMakeRect(0,0,MAX(bounds.size.width,390),MAX(bounds.size.height,300))];
    [self button:@"Use Selected File" action:@selector(useSelected:) x:12 width:145];
    [self button:@"Open File…" action:@selector(openFile:) x:165 width:110];
    _save=[self button:@"Save Copy…" action:@selector(saveCopy:) x:283 width:105]; _save.enabled=NO;
    _status=[NSTextField wrappingLabelWithString:@"Select a video to inspect its embedded subtitles, or use Open File…."];
    _status.frame=NSMakeRect(16,178,_view.bounds.size.width-32,52);
    _status.autoresizingMask=NSViewWidthSizable|NSViewMinYMargin; [_view addSubview:_status];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:NSMakeRect(16,65,_view.bounds.size.width-32,105)];
    scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable; scroll.hasVerticalScroller=YES; scroll.hasHorizontalScroller=YES;
    _table=[[NSTableView alloc] initWithFrame:scroll.bounds]; _table.delegate=self; _table.dataSource=self;
    _table.columnAutoresizingStyle=NSTableViewLastColumnOnlyAutoresizingStyle;
    NSArray *ids=@[@"forced",@"track",@"language",@"format",@"name"];
    NSArray *labels=@[@"Forced",@"Track",@"Language",@"Format",@"Track Name"];
    NSArray *widths=@[@50,@40,@60,@55,@180];
    for(NSUInteger i=0;i<ids.count;i++) {
        NSTableColumn *col=[[NSTableColumn alloc] initWithIdentifier:ids[i]];
        col.title=labels[i]; col.width=[widths[i] doubleValue]; col.editable=[ids[i] isEqual:@"forced"];
        col.minWidth=i==4 ? 90 : [widths[i] doubleValue];
        col.resizingMask=i==4 ? NSTableColumnAutoresizingMask|NSTableColumnUserResizingMask : NSTableColumnNoResizing;
        if(i!=4) col.maxWidth=[widths[i] doubleValue];
        if(col.editable) { NSButtonCell *cell=[[NSButtonCell alloc] init]; [cell setButtonType:NSButtonTypeSwitch]; cell.title=@""; col.dataCell=cell; }
        [_table addTableColumn:col];
    }
    scroll.documentView=_table; [_view addSubview:scroll];
    _forcedMode=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [_forcedMode addItemsWithTitles:@[@"No forced samples",@"Some samples are forced",@"All samples are forced",@"Mixed sample descriptions"]];
    _forcedMode.menu.autoenablesItems=NO;
    [_forcedMode itemAtIndex:MZSubtitleForcedMixed].enabled=NO;
    _forcedMode.target=self; _forcedMode.action=@selector(forcedModeChanged:);
    [_view addSubview:_forcedMode];
    NSTextField *companionLabel=[NSTextField labelWithString:@"Forced companion for the selected regular track:"];
    companionLabel.font=[NSFont systemFontOfSize:11]; [_view addSubview:companionLabel];
    _companion=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    _companion.menu.autoenablesItems=NO;
    _companion.target=self; _companion.action=@selector(companionChanged:); [_view addSubview:_companion];
    _language=[[NSTextField alloc] initWithFrame:NSZeroRect]; _language.delegate=self;
    _group=[[NSTextField alloc] initWithFrame:NSZeroRect]; _group.delegate=self;
    _extendedLanguage=[[NSTextField alloc] initWithFrame:NSZeroRect]; _extendedLanguage.delegate=self;
    _language.placeholderString=@"eng"; _group.placeholderString=@"2"; _extendedLanguage.placeholderString=@"Optional, e.g. en-US";
    _enabled=[NSButton checkboxWithTitle:@"Enabled" target:self action:@selector(settingsChanged:)];
    NSStackView *metadata=[NSStackView stackViewWithViews:@[[NSTextField labelWithString:@"Language:"],_language,[NSTextField labelWithString:@"Group:"],_group,_enabled]];
    metadata.orientation=NSUserInterfaceLayoutOrientationHorizontal; metadata.spacing=6; [_view addSubview:metadata];
    NSStackView *tagRow=[NSStackView stackViewWithViews:@[[NSTextField labelWithString:@"Language tag:"],_extendedLanguage]];
    tagRow.orientation=NSUserInterfaceLayoutOrientationHorizontal; tagRow.spacing=6; [_view addSubview:tagRow];
    _configurePair=[NSButton buttonWithTitle:@"Configure Pair" target:self action:@selector(configurePair:)];
    _configurePair.toolTip=@"Match the companion’s language, configure the subtitle group and forced flags, and move any audio defaults for the regular track to its companion.";
    [_view addSubview:_configurePair];
    _audioDefaults=[[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
    _audioDefaults.toolTip=@"Choose the default subtitle for each audio track. For a subtitle pair, select its forced companion.";
    [_view addSubview:_audioDefaults];
    _trackStatus=[NSTextField wrappingLabelWithString:@"Select a subtitle track to inspect its forced flags."];
    _trackStatus.maximumNumberOfLines=3;
    _trackStatus.font=[NSFont systemFontOfSize:11]; [_view addSubview:_trackStatus];
    NSTextField *help=[NSTextField wrappingLabelWithString:@"Write saves subtitle settings with the selected file’s metadata. Save Copy… exports a separate subtitle copy."];
    help.frame=NSMakeRect(16,8,_view.bounds.size.width-32,52); help.font=[NSFont systemFontOfSize:11]; help.autoresizingMask=NSViewWidthSizable; [_view addSubview:help];
    // Anchor to the tab edges so the editor fills both small and maximized windows.
    NSButton *selected=_view.subviews[0], *open=_view.subviews[1];
    for(NSView *child in _view.subviews) child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        [selected.leadingAnchor constraintEqualToAnchor:_view.leadingAnchor constant:12],
        [selected.topAnchor constraintEqualToAnchor:_view.topAnchor constant:16],
        [selected.widthAnchor constraintEqualToConstant:125],
        [open.leadingAnchor constraintEqualToAnchor:selected.trailingAnchor constant:8],
        [open.centerYAnchor constraintEqualToAnchor:selected.centerYAnchor],
        [open.widthAnchor constraintEqualToConstant:95],
        [_save.leadingAnchor constraintEqualToAnchor:open.trailingAnchor constant:8],
        [_save.centerYAnchor constraintEqualToAnchor:selected.centerYAnchor],
        [_save.widthAnchor constraintEqualToConstant:100],
        [_status.leadingAnchor constraintEqualToAnchor:_view.leadingAnchor constant:16],
        [_status.trailingAnchor constraintEqualToAnchor:_view.trailingAnchor constant:-16],
        [_status.topAnchor constraintEqualToAnchor:selected.bottomAnchor constant:12],
        [scroll.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:_forcedMode.topAnchor constant:-12],
        [_forcedMode.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_forcedMode.trailingAnchor constraintLessThanOrEqualToAnchor:_status.trailingAnchor],
        [companionLabel.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [companionLabel.topAnchor constraintEqualToAnchor:_forcedMode.bottomAnchor constant:8],
        [_companion.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_companion.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [_companion.topAnchor constraintEqualToAnchor:companionLabel.bottomAnchor constant:4],
        [metadata.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [metadata.trailingAnchor constraintLessThanOrEqualToAnchor:_status.trailingAnchor],
        [metadata.topAnchor constraintEqualToAnchor:_companion.bottomAnchor constant:8],
        [_language.widthAnchor constraintEqualToConstant:55],
        [_group.widthAnchor constraintEqualToConstant:45],
        [tagRow.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [tagRow.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [tagRow.topAnchor constraintEqualToAnchor:metadata.bottomAnchor constant:8],
        [_configurePair.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_audioDefaults.leadingAnchor constraintEqualToAnchor:_configurePair.trailingAnchor constant:8],
        [_audioDefaults.centerYAnchor constraintEqualToAnchor:_configurePair.centerYAnchor],
        [_audioDefaults.trailingAnchor constraintLessThanOrEqualToAnchor:_status.trailingAnchor],
        [_configurePair.topAnchor constraintEqualToAnchor:tagRow.bottomAnchor constant:8],
        [_trackStatus.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_trackStatus.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [_trackStatus.topAnchor constraintEqualToAnchor:_configurePair.bottomAnchor constant:6],
        [_trackStatus.bottomAnchor constraintEqualToAnchor:help.topAnchor constant:-12],
        [help.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [help.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [help.bottomAnchor constraintEqualToAnchor:_view.bottomAnchor constant:-12]
    ]];
    tab.view=_view; [tabs addTabViewItem:tab];
    [_files addObserver:self forKeyPath:@"selectedObjects" options:NSKeyValueObservingOptionInitial context:MZSubtitleSelectionContext];
    return self;
}
- (void)updateSaveButton { _save.enabled=!_saving && !_settingsError && _file.editableTrackCount>0 && [_file validatePairings:NULL]; }
- (void)clearFile {
     _edits=nil;
     _file=nil; [_table reloadData]; [self updateSaveButton]; [self updateSelectedTrack];
}
- (void)recordEdits {
    if(!_edits || !_file) return;
    NSDictionary *pending=[_file pendingEdits];
    if(_settingsError) {
        NSMutableDictionary *invalid=[NSMutableDictionary dictionaryWithDictionary:pending ?: @{}];
        invalid[@"inputError"]=_settingsError;
        pending=invalid;
    }
    _edits.subtitleEdits=pending;
}
- (MZSubtitleTrack *)selectedTrack {
    NSInteger row=_table.selectedRow;
    return row>=0 && (NSUInteger)row<_file.tracks.count ? _file.tracks[row] : nil;
}
- (void)updateSelectedTrack {
    MZSubtitleTrack *track=[self selectedTrack];
    if(_settingsError) {
        // The invalid text is about to be replaced, so it must not block writing.
        _settingsError=nil;
        [self recordEdits];
    }
    _forcedMode.enabled=track.editable;
    [_forcedMode selectItemAtIndex:track.forcedMode];
    [self updateAudioDefaults];
    [_companion removeAllItems]; [_companion addItemWithTitle:@"None"]; _companion.lastItem.representedObject=@0;
    for(MZSubtitleTrack *candidate in _file.tracks) {
        if(candidate==track) continue;
        [_companion addItemWithTitle:[NSString stringWithFormat:@"Track %u — %@ (%@)",candidate.trackID,candidate.name ?: @"Unnamed subtitle track",candidate.language]];
        _companion.lastItem.representedObject=@(candidate.trackID); _companion.lastItem.enabled=candidate.editable;
    }
    NSMenuItem *selected=nil;
    for(NSMenuItem *item in _companion.itemArray) if([item.representedObject unsignedIntValue]==track.forcedCompanionTrackID) selected=item;
    if(!selected && track.forcedCompanionTrackID) {
        [_companion addItemWithTitle:[NSString stringWithFormat:@"Invalid reference — track %u",track.forcedCompanionTrackID]];
        selected=_companion.lastItem; selected.representedObject=@(track.forcedCompanionTrackID);
    }
    [_companion selectItem:selected ?: _companion.itemArray.firstObject];
    _companion.enabled=track.editable;
    _language.stringValue=track.language ?: @""; _group.stringValue=track ? [NSString stringWithFormat:@"%d",track.alternateGroup] : @"";
    _extendedLanguage.stringValue=track.extendedLanguage ?: @""; _enabled.state=track.enabled ? NSControlStateValueOn : NSControlStateValueOff;
    _language.enabled=_group.enabled=_extendedLanguage.enabled=_enabled.enabled=track.editable;
    _configurePair.enabled=track.editable && track.forcedCompanionTrackID>0;
    [self updateValidationStatus];
}
- (void)updateAudioDefaults {
    [_audioDefaults removeAllItems];
    [_audioDefaults addItemWithTitle:@"Audio defaults"];
    _audioDefaults.enabled=_file.audioTracks.count>0 && _file.editableTrackCount>0;
    for(MZSubtitleAudioTrack *audio in _file.audioTracks) {
        NSString *title=[NSString stringWithFormat:@"Track %u — %@ (%@)",audio.trackID,audio.name ?: @"Audio",audio.language];
        [_audioDefaults addItemWithTitle:title];
        NSMenu *choices=[[NSMenu alloc] initWithTitle:title];
        choices.autoenablesItems=NO;
        _audioDefaults.lastItem.submenu=choices;
        NSMenuItem *none=[choices addItemWithTitle:@"None" action:@selector(audioDefaultChanged:) keyEquivalent:@""];
        none.target=self; none.representedObject=audio;
        none.state=audio.followsTrackID ? NSControlStateValueOff : NSControlStateValueOn;
        for(MZSubtitleTrack *subtitle in _file.tracks) {
            NSString *name=[NSString stringWithFormat:@"Track %u — %@ (%@)",subtitle.trackID,subtitle.name ?: @"Subtitle",subtitle.language];
            NSMenuItem *item=[choices addItemWithTitle:name action:@selector(audioDefaultChanged:) keyEquivalent:@""];
            item.target=self; item.representedObject=audio; item.tag=subtitle.trackID;
            item.enabled=subtitle.editable && !subtitle.forcedCompanionTrackID;
            if(subtitle.forcedCompanionTrackID)
                item.toolTip=[NSString stringWithFormat:@"Choose this pair’s forced companion, track %u.",subtitle.forcedCompanionTrackID];
            item.state=audio.followsTrackID==subtitle.trackID ? NSControlStateValueOn : NSControlStateValueOff;
        }
    }
}
- (void)audioDefaultChanged:(NSMenuItem *)item {
    MZSubtitleAudioTrack *audio=item.representedObject;
    audio.followsTrackID=(uint32_t)item.tag;
    [self recordEdits];
    [self updateAudioDefaults];
    [self updateValidationStatus];
}
- (void)updateValidationStatus {
    MZSubtitleTrack *track=[self selectedTrack]; NSError *error=nil;
    if(!track) _trackStatus.stringValue=@"Select a subtitle track to inspect its forced flags.";
    else if(!track.editable) _trackStatus.stringValue=track.unsupportedReason;
    else if(_settingsError) _trackStatus.stringValue=_settingsError;
    else if(![_file validatePairings:&error]) _trackStatus.stringValue=error.localizedDescription;
    else if(track.forcedCompanionTrackID) _trackStatus.stringValue=[NSString stringWithFormat:@"Pair valid: track %u → %u; language %@; group %d. The companion forces all samples.",track.trackID,track.forcedCompanionTrackID,track.language,track.alternateGroup];
    else _trackStatus.stringValue=track.hasForcedSamples ? @"The source file has the some-samples-forced flag set." : @"The source file has the some-samples-forced flag cleared.";
    _trackStatus.toolTip=_trackStatus.stringValue; [self updateSaveButton];
}
- (void)companionChanged:(id)sender {
    MZSubtitleTrack *track=[self selectedTrack]; if(!track.editable) return;
    track.forcedCompanionTrackID=[_companion.selectedItem.representedObject unsignedIntValue];
    [self recordEdits];
    [self updateSelectedTrack];
}
- (void)settingsChanged:(id)sender {
    MZSubtitleTrack *track=[self selectedTrack]; if(!track.editable) return;
    NSInteger group=0; NSScanner *scanner=[NSScanner scannerWithString:_group.stringValue];
     _settingsError=nil;
    if(![scanner scanInteger:&group] || !scanner.isAtEnd || group<0 || group>INT16_MAX) _settingsError=[@"Alternate group must be a whole number between 0 and 32767." copy];
    else {
        track.language=[_language.stringValue lowercaseString]; track.alternateGroup=(int16_t)group;
        track.extendedLanguage=[_extendedLanguage.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        track.enabled=_enabled.state==NSControlStateValueOn; [_table reloadData];
    }
    [self recordEdits];
    [self updateValidationStatus];
}
- (void)controlTextDidEndEditing:(NSNotification *)notification { [self settingsChanged:notification.object]; }
- (void)configurePair:(id)sender {
    [self settingsChanged:nil]; if(_settingsError) return;
    NSError *error=nil;
    if(![_file matchCompanionSettingsForTrack:[self selectedTrack] error:&error]) {
        _settingsError=[error.localizedDescription copy]; [self updateValidationStatus]; return;
    }
    [self recordEdits];
    [_table reloadData]; [self updateSelectedTrack];
}
- (void)forcedModeChanged:(NSPopUpButton *)sender {
    MZSubtitleTrack *track=[self selectedTrack];
    if(!track.editable) return;
    track.forcedMode=(MZSubtitleForcedMode)sender.indexOfSelectedItem;
    [self recordEdits];
    [_table reloadData]; [self updateSelectedTrack];
}
- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    if(notification.object==_table) [self updateSelectedTrack];
}
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if(context==MZSubtitleSelectionContext) {
        NSArray *selected=[_files selectedObjects];
        if(selected.count==1) {
            NSString *path=[selected.firstObject loadedFileName];
            if(path.length) {
                NSURL *url=[NSURL fileURLWithPath:path];
                if(![_file.url isEqual:url] || _edits!=selected.firstObject) [self loadURL:url];
                return;
            }
        }
        ++_loadGeneration; [self clearFile];
        _status.stringValue=selected.count>1 ? @"Select one video to inspect its subtitles, or use Open File…." : @"Select a video to inspect its embedded subtitles, or use Open File….";
    } else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}
- (void)loadURL:(NSURL *)url {
    NSUInteger generation=++_loadGeneration;
    [self clearFile];
    NSArray *selected=[_files selectedObjects];
    if(selected.count==1 && [[selected.firstObject loadedFileName] isEqual:url.path])
        _edits=selected.firstObject;
    _status.stringValue=[NSString stringWithFormat:@"%@ — Loading embedded subtitles…",url.lastPathComponent];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
      @autoreleasepool {
        NSError *error=nil;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:url error:&error];

        dispatch_async(dispatch_get_main_queue(), ^{
            // A slower earlier selection must never replace the current video.
            if(generation==_loadGeneration) {
                NSError *restoreError=nil;
                NSDictionary *pending=_edits.subtitleEdits;
                if(file && pending) {
                    if(pending[@"inputError"]) {
                        // Invalid field text was discarded when the selection changed.
                        NSMutableDictionary *validFields=[pending mutableCopy];
                        [validFields removeObjectForKey:@"inputError"];
                        _edits.subtitleEdits=validFields.count ? validFields : nil;
                        pending=_edits.subtitleEdits;
                    }
                    if(pending && (![MZSubtitleFile sourceURL:url matchesPendingEdits:pending error:&restoreError] ||
                       ![file applyPendingEdits:pending error:&restoreError])) _edits.subtitleEdits=nil;
                }
                 _file=file; [_table reloadData]; [self updateSaveButton];
                if(file.tracks.count) [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
                [self updateSelectedTrack];
                if(restoreError) _status.stringValue=restoreError.localizedDescription;
                else if(file) _status.stringValue=[NSString stringWithFormat:@"%@ — %lu subtitle track(s): %lu editable, %lu unsupported.%@",url.lastPathComponent,
                    (unsigned long)file.tracks.count,(unsigned long)file.editableTrackCount,
                    (unsigned long)(file.tracks.count-file.editableTrackCount),file.tracks.count ? @"" : @" No embedded subtitles found."];
                else _status.stringValue=[NSString stringWithFormat:@"%@ — %@",url.lastPathComponent,error.localizedDescription ?: @"Could not read subtitles."];
            }

        });
      }
    });
}
- (void)openFile:(id)sender {
    NSOpenPanel *panel=[NSOpenPanel openPanel]; panel.allowedFileTypes=@[@"mp4",@"m4v",@"mov"]; panel.allowsMultipleSelection=NO;
    if([panel runModal]==NSModalResponseOK) [self loadURL:panel.URL];
}
- (void)useSelected:(id)sender {
    NSArray *selected=[_files selectedObjects];
    if(selected.count!=1) {
        ++_loadGeneration; [self clearFile];
        _status.stringValue=@"Select exactly one file in the file list, or use Open File…."; return;
    }
    MetaEdits *edit=selected.firstObject;
    [self loadURL:[NSURL fileURLWithPath:[edit loadedFileName]]];
}
- (void)saveCopy:(id)sender {
    if(_saving || !_file.editableTrackCount) return;
    if(![_view.window makeFirstResponder:nil]) return;
    if(_settingsError || ![_file validatePairings:NULL]) { [self updateValidationStatus]; return; }
    NSSavePanel *panel=[NSSavePanel savePanel]; panel.allowedFileTypes=@[_file.url.pathExtension];
    panel.nameFieldStringValue=[NSString stringWithFormat:@"%@-subtitles.%@",[_file.url.lastPathComponent stringByDeletingPathExtension],_file.url.pathExtension];
    if([panel runModal]!=NSModalResponseOK) return;
    // A private model snapshot lets the user continue editing while the file is copied.
    NSError *error=nil;
    MZSubtitleFile *snapshot=[_file snapshotWithEdits:&error];
    if(!snapshot) { [NSApp presentError:error]; return; }
    MZSubtitleFile *source=_file;
    NSURL *destination=[panel.URL copy]; _saving=YES; [self updateSaveButton]; _status.stringValue=@"Saving subtitle copy…";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSError *failure=nil; BOOL ok=[snapshot saveCopyToURL:destination error:&failure];

        dispatch_async(dispatch_get_main_queue(), ^{
            _saving=NO; [self updateSaveButton];
            if(ok && _file==source) _status.stringValue=[NSString stringWithFormat:@"Saved %@. Original file preserved.",destination.lastPathComponent];
            else if(!ok) [NSApp presentError:failure];

        });
    });
}
- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView { return _file.tracks.count; }
- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    MZSubtitleTrack *track=_file.tracks[row];
    if([column.identifier isEqual:@"track"]) return @(track.trackID);
    if([column.identifier isEqual:@"language"]) return track.language;
    if([column.identifier isEqual:@"name"]) return track.name.length ? track.name : @"Unnamed subtitle track";
    if([column.identifier isEqual:@"format"]) return track.format;
    if([column.identifier isEqual:@"support"]) return track.editable ? @"Editable" : track.unsupportedReason;
    if([column.identifier isEqual:@"forced"]) return @(track.editable && track.forced);
    if(!track.editable) return @"Unavailable";
    return nil;
}
- (void)tableView:(NSTableView *)tableView setObjectValue:(id)value forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    MZSubtitleTrack *track=_file.tracks[row];
    if(track.editable && [column.identifier isEqual:@"forced"]) {
        track.forced=[value boolValue];
        [self recordEdits];
    }
    [self updateSelectedTrack];
}
- (BOOL)tableView:(NSTableView *)tableView shouldEditTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    return [column.identifier isEqual:@"forced"] && ((MZSubtitleTrack *)_file.tracks[row]).editable;
}
- (void)tableView:(NSTableView *)tableView willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    if([column.identifier isEqual:@"forced"]) [cell setEnabled:((MZSubtitleTrack *)_file.tracks[row]).editable];
}
- (NSString *)tableView:(NSTableView *)tableView toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)point {
    MZSubtitleTrack *track=_file.tracks[row];
    return track.editable ? track.name : track.unsupportedReason;
}
- (void)dealloc {
    [_files removeObserver:self forKeyPath:@"selectedObjects" context:MZSubtitleSelectionContext];
}
@end
