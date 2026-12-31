#import "SubtitleTestCase.h"

static NSData *namedTrackFixture(uint32_t trackID, NSString *handler, NSArray *formats, uint32_t flags, BOOL version1, uint32_t chapterID, NSData *nameAtom, NSData *handlerName, BOOL legacyHandler) {
    NSMutableData *tk=[NSMutableData dataWithLength:version1 ? 24:16]; uint8_t version=version1?1:0;
    [tk replaceBytesInRange:NSMakeRange(0,1) withBytes:&version]; [tk replaceBytesInRange:NSMakeRange(version1?20:12,4) withBytes:word(trackID).bytes];
    NSMutableData *md=[NSMutableData dataWithLength:version1?34:22]; [md replaceBytesInRange:NSMakeRange(0,1) withBytes:&version];
    uint16_t lang=CFSwapInt16HostToBig((5<<10)|(14<<5)|7); [md replaceBytesInRange:NSMakeRange(version1?32:20,2) withBytes:&lang];
    NSMutableData *entry=[NSMutableData dataWithLength:30]; [entry replaceBytesInRange:NSMakeRange(8,4) withBytes:word(flags).bytes];
    NSMutableArray *entries=[NSMutableArray arrayWithObjects:word(0),word((uint32_t)formats.count),nil];
    for(NSString *format in formats) [entries addObject:box(format,entry)];
    NSData *stsd=box(@"stsd",join(entries));
    NSData *hdlr=box(@"hdlr",join(@[word(0),word(legacyHandler ? 0x6D686C72 : 0),[handler dataUsingEncoding:NSASCIIStringEncoding],word(0),word(0),word(0),handlerName ?: [NSData data]]));
    NSMutableArray *parts=[NSMutableArray arrayWithObjects:box(@"tkhd",tk),box(@"mdia",join(@[box(@"mdhd",md),hdlr,box(@"minf",box(@"stbl",stsd))])),nil];
    if(chapterID) [parts addObject:box(@"tref",box(@"chap",word(chapterID)))];
    if(nameAtom) [parts addObject:box(@"udta",nameAtom)];
    return box(@"trak",join(parts));
}
static NSData *trackFixture(uint32_t trackID, NSString *handler, NSArray *formats, uint32_t flags, BOOL version1, uint32_t chapterID) {
    return namedTrackFixture(trackID,handler,formats,flags,version1,chapterID,nil,nil,NO);
}
static NSData *fixture(uint32_t flags, BOOL extended, BOOL version1) {
    NSData *trak=trackFixture(7,@"sbtl",@[@"tx3g"],flags,version1,0);
    NSData *moov=box(@"moov",trak);
    if(extended) { uint64_t size=CFSwapInt64HostToBig(trak.length+16); moov=join(@[word(1),[@"moov" dataUsingEncoding:NSASCIIStringEncoding],[NSData dataWithBytes:&size length:8],trak]); }
    return join(@[box(@"ftyp",[@"isom0000isom" dataUsingEncoding:NSASCIIStringEncoding]),moov,box(@"mdat",[@"unchanged video audio captions chapters artwork" dataUsingEncoding:NSUTF8StringEncoding])]);
}

@interface SubtitleTests : SubtitleTestCase
@end

@implementation SubtitleTests

- (void)testForcedFlags {
    for(NSNumber *ext in @[@NO,@YES]) for(NSNumber *ver in @[@NO,@YES]) for(NSNumber *flag in @[@0,@0x20000000,@0x40000000,@0x80000000,@0xC0000000]) {
        NSData *original=fixture(flag.unsignedIntValue,ext.boolValue,ver.boolValue); [original writeToURL:source atomically:YES]; NSError *error=nil;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:source error:&error];
        XCTAssertTrue(file!=nil,@"%@",error); XCTAssertTrue(file.tracks.count==1,@"one timed-text track");
        MZSubtitleTrack *track=file.tracks[0]; XCTAssertTrue(track.trackID==7 && [track.language isEqual:@"eng"],@"track id and language");
        XCTAssertTrue(track.editable && file.editableTrackCount==1 && [track.format isEqual:@"tx3g"],@"timed text is editable");
        XCTAssertTrue(track.forced==((flag.unsignedIntValue&0x80000000)!=0),@"Apple all-forced bit");
        track.forced=YES;
        NSURL *out=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]]];
        XCTAssertTrue([file saveCopyToURL:out error:&error],@"%@",error);
        XCTAssertTrue([[NSData dataWithContentsOfURL:source] isEqual:original],@"original preserved byte-for-byte");
        NSData *saved=[NSData dataWithContentsOfURL:out]; XCTAssertTrue(saved.length==original.length,@"sample offsets and file size unchanged");
        NSUInteger changes=0; for(NSUInteger i=0;i<original.length;i++) changes+=((const uint8_t *)original.bytes)[i]!=((const uint8_t *)saved.bytes)[i];
        XCTAssertTrue(changes<=1,@"only the high flag byte changes");
        MZSubtitleFile *reload=[[MZSubtitleFile alloc] initWithURL:out error:&error]; XCTAssertTrue(((MZSubtitleTrack *)reload.tracks[0]).forced,@"forced flag survives reload");
        XCTAssertTrue([saved isEqual:fixture(flag.unsignedIntValue|0xC0000000,ext.boolValue,ver.boolValue)],@"all-forced writes both display flags");
        XCTAssertTrue(![file saveCopyToURL:source error:&error],@"cannot overwrite source");
        XCTAssertTrue(![file saveCopyToURL:out error:&error],@"cannot overwrite an existing destination");
        MZSubtitleTrack *loaded=reload.tracks[0]; loaded.forced=NO;
        NSURL *clear=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]]];
        XCTAssertTrue([reload saveCopyToURL:clear error:&error],@"%@",error);
        MZSubtitleFile *cleared=[[MZSubtitleFile alloc] initWithURL:clear error:&error];
        XCTAssertTrue(((MZSubtitleTrack *)cleared.tracks[0]).forcedMode==MZSubtitleForcedNone,@"No forced samples clears both flags");
        XCTAssertTrue([[NSData dataWithContentsOfURL:clear] isEqual:fixture(flag.unsignedIntValue&~0xC0000000u,ext.boolValue,ver.boolValue)],@"unrelated display flags survive");
        ((MZSubtitleTrack *)cleared.tracks[0]).forcedMode=MZSubtitleForcedSome;
        NSURL *some=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        XCTAssertTrue([[cleared snapshotWithEdits:&error] saveCopyToURL:some error:&error],@"%@",error);
        XCTAssertTrue([[NSData dataWithContentsOfURL:some] isEqual:fixture((flag.unsignedIntValue&~0xC0000000u)|0x40000000,ext.boolValue,ver.boolValue)],@"Some writes only the some-forced bit");
    }
}

- (void)testDifferentFlagsInOneTrack {
    // Descriptions in one track can differ. An explicit mode applies to all entries.
    NSMutableData *descriptions=[box(@"moov",trackFixture(7,@"sbtl",@[@"tx3g",@"tx3g"],0,NO,0)) mutableCopy];
    NSRange last=[descriptions rangeOfData:[@"tx3g" dataUsingEncoding:NSASCIIStringEncoding] options:NSDataSearchBackwards range:NSMakeRange(0,descriptions.length)];
    [descriptions replaceBytesInRange:NSMakeRange(last.location+12,4) withBytes:word(0x60000000).bytes];
    [descriptions writeToURL:source atomically:YES];
    NSError *descriptionError=nil;
    MZSubtitleFile *varied=[[MZSubtitleFile alloc] initWithURL:source error:&descriptionError];
    MZSubtitleTrack *multi=[varied trackWithID:7];
    XCTAssertTrue(multi.forcedMode==MZSubtitleForcedMixed && multi.hasForcedSamples,@"mixed display flags recognized");
    NSURL *preserved=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"preserved.mp4"]];
    XCTAssertTrue([[varied snapshotWithEdits:&descriptionError] saveCopyToURL:preserved error:&descriptionError],@"%@",descriptionError);
    XCTAssertTrue([[NSData dataWithContentsOfURL:preserved] isEqual:descriptions],@"unedited mixed flags preserved");
    multi.forcedMode=MZSubtitleForcedNone;
    NSURL *uniform=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"uniform.mp4"]];
    XCTAssertTrue([varied saveCopyToURL:uniform error:&descriptionError],@"%@",descriptionError);
    [descriptions replaceBytesInRange:NSMakeRange(last.location+12,4) withBytes:word(0x20000000).bytes];
    XCTAssertTrue([[NSData dataWithContentsOfURL:uniform] isEqual:descriptions],@"explicit None clears forced flags across all descriptions");
}

- (void)testTrackNames {
    // Track labels from common muxers, QuickTime Unicode names, and legacy handlers.
    NSData *handlerLabel=[@"English SDH\0" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *tnamLabel=join(@[word(0),[NSData dataWithBytes:(uint8_t[2]){0,0} length:2],[@"English – Forced\0" dataUsingEncoding:NSUTF16StringEncoding]]);
    NSData *pascalLabel=join(@[[NSData dataWithBytes:(uint8_t[1]){11} length:1],[@"English SDH" dataUsingEncoding:NSUTF8StringEncoding]]);
    NSArray *nameCases=@[
        @[box(@"name",[@"English (SDH)\0" dataUsingEncoding:NSUTF8StringEncoding]),handlerLabel,@NO,@"English (SDH)"],
        @[box(@"tnam",tnamLabel),handlerLabel,@NO,@"English – Forced"],
        @[[NSData data],handlerLabel,@NO,@"English SDH"],
        @[[NSData data],pascalLabel,@YES,@"English SDH"],
        @[box(@"tnam",word(0)),handlerLabel,@NO,@"English SDH"],
        @[[NSData data],[NSData data],@NO,@""]
    ];
    for(NSArray *test in nameCases) {
        NSData *original=box(@"moov",namedTrackFixture(7,@"sbtl",@[@"tx3g"],0,NO,0,test[0],test[1],[test[2] boolValue]));
        [original writeToURL:source atomically:YES]; NSError *error=nil;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:source error:&error];
        XCTAssertTrue(file.tracks.count==1,@"%@",error);
        MZSubtitleTrack *track=file.tracks[0];
        XCTAssertTrue([(track.name ?: @"") isEqual:test[3]],@"embedded track name decoded with fallback");
        track.forced=YES;
        NSURL *out=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        XCTAssertTrue([file saveCopyToURL:out error:&error],@"%@",error);
        MZSubtitleFile *reload=[[MZSubtitleFile alloc] initWithURL:out error:&error];
        XCTAssertTrue([(((MZSubtitleTrack *)reload.tracks[0]).name ?: @"") isEqual:test[3]],@"track name survives forced-flag edit");
    }
}

- (void)testUnsupportedTracks {
    // Mixed files expose unsupported subtitles while excluding audio/video and chapters.
    NSArray *unsupported=@[
        trackFixture(8,@"subt",@[@"wvtt"],0,NO,0),
        trackFixture(9,@"subt",@[@"stpp"],0,NO,0),
        trackFixture(10,@"subp",@[@"subp"],0,NO,0),
        trackFixture(11,@"clcp",@[@"c608"],0,NO,0),
        trackFixture(12,@"subt",@[@"zzzz"],0,NO,0),
        trackFixture(13,@"sbtl",@[@"tx3g",@"wvtt"],0xC0000000,NO,0),
        trackFixture(14,@"subt",@[],0,NO,0)
    ];
    NSMutableArray *mixed=[NSMutableArray arrayWithObject:trackFixture(7,@"sbtl",@[@"tx3g"],0,NO,0)];
    [mixed addObjectsFromArray:unsupported];
    [mixed addObjectsFromArray:@[trackFixture(20,@"soun",@[@"mp4a"],0,NO,0),trackFixture(21,@"vide",@[@"avc1"],0,NO,22),trackFixture(22,@"text",@[@"text"],0,NO,0)]];
    NSData *mixedData=box(@"moov",join(mixed)); [mixedData writeToURL:source atomically:YES];
    NSError *mixedError=nil;
    MZSubtitleFile *mixedFile=[[MZSubtitleFile alloc] initWithURL:source error:&mixedError];
    XCTAssertTrue(mixedFile.tracks.count==8 && mixedFile.editableTrackCount==1,@"show all subtitle formats, excluding chapters/audio/video");
    for(NSUInteger i=1;i<mixedFile.tracks.count;i++) {
        MZSubtitleTrack *track=mixedFile.tracks[i];
        XCTAssertTrue(!track.editable && track.unsupportedReason.length>0 && track.format.length>0,@"unsupported formats have an explanation");
        track.forced=!track.forced; // Even an accidental model edit must not alter unsupported tracks.
    }
    ((MZSubtitleTrack *)mixedFile.tracks[0]).forced=YES;
    NSURL *mixedOut=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"mixed.mp4"]];
    XCTAssertTrue([mixedFile saveCopyToURL:mixedOut error:&mixedError],@"%@",mixedError);
    NSData *mixedSaved=[NSData dataWithContentsOfURL:mixedOut];
    XCTAssertTrue(mixedSaved.length==mixedData.length,@"mixed track file size unchanged");
    NSUInteger mixedChanges=0;
    for(NSUInteger i=0;i<mixedData.length;i++) mixedChanges+=((const uint8_t *)mixedData.bytes)[i]!=((const uint8_t *)mixedSaved.bytes)[i];
    XCTAssertTrue(mixedChanges==1,@"only the editable track's forced byte changes");
    XCTAssertTrue([[NSData dataWithContentsOfURL:source] isEqual:mixedData],@"mixed source unchanged");
    [box(@"moov",join(unsupported)) writeToURL:source atomically:YES];
    MZSubtitleFile *readOnly=[[MZSubtitleFile alloc] initWithURL:source error:&mixedError];
    XCTAssertTrue(readOnly.tracks.count==7 && readOnly.editableTrackCount==0,@"unsupported-only file is inspectable");
    XCTAssertTrue(![readOnly saveCopyToURL:[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"readonly.mp4"]] error:&mixedError],@"cannot save unsupported-only subtitles");
}

- (void)testMalformedFiles {
    for(NSData *bad in @[[NSData data],word(99),box(@"moov",word(0)),join(@[box(@"moov",[NSData data]),box(@"moov",[NSData data])]),box(@"moof",[NSData data])]) {
        [bad writeToURL:source atomically:YES]; NSError *error=nil;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:source error:&error]; XCTAssertTrue(!file && error!=nil,@"malformed/fragmented files rejected");
    }
}

- (void)testForcedFlagKeepsMedia {
    for(NSString *name in @[@"subtitles-movie-box-front",@"subtitles-movie-box-end"]) {
        NSURL *video=[self copySample:name]; NSError *error=nil;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:video error:&error]; XCTAssertEqual(file.tracks.count,2,@"%@",error);
        ((MZSubtitleTrack *)file.tracks[0]).forced=YES;
        NSURL *out=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        out=[out URLByAppendingPathExtension:@"mp4"];
        XCTAssertTrue([file saveCopyToURL:out error:&error],@"%@",error);
        [self assertMediaIn:out isSameAsIn:video];
    }
}

@end
