#import <Foundation/Foundation.h>
#import "MZSubtitleFile.h"
#import <AVFoundation/AVFoundation.h>
static void check(BOOL ok, NSString *why) { if(!ok) { NSLog(@"FAIL: %@",why); exit(1); } }
static NSData *word(uint32_t value) { value=CFSwapInt32HostToBig(value); return [NSData dataWithBytes:&value length:4]; }
static NSData *join(NSArray *parts) { NSMutableData *data=[NSMutableData data]; for(NSData *part in parts) [data appendData:part]; return data; }
static NSData *box(NSString *type, NSData *body) { return join(@[word((uint32_t)body.length+8),[type dataUsingEncoding:NSASCIIStringEncoding],body]); }
static void put(NSMutableData *data, NSUInteger offset, NSData *value) { [data replaceBytesInRange:NSMakeRange(offset,value.length) withBytes:value.bytes]; }
static NSData *track(uint32_t identifier, NSString *handler, NSString *language, NSString *tag, int16_t group, BOOL enabled, BOOL forced, NSArray *references, BOOL version1) {
    NSMutableData *tk=[NSMutableData dataWithLength:version1?96:84];
    put(tk,0,word((version1?0x01000000:0)|3)); if(!enabled) put(tk,0,word((version1?0x01000000:0)|2));
    put(tk,version1?20:12,word(identifier));
    uint16_t packed=CFSwapInt16HostToBig((uint16_t)group);
    [tk replaceBytesInRange:NSMakeRange(version1?46:34,2) withBytes:&packed];
    NSMutableData *md=[NSMutableData dataWithLength:version1?36:24]; put(md,0,word(version1?0x01000000:0));
    packed=0; for(NSUInteger i=0;i<3;i++) packed=(packed<<5)|([language characterAtIndex:i]-0x60);
    packed=CFSwapInt16HostToBig(packed); [md replaceBytesInRange:NSMakeRange(version1?32:20,2) withBytes:&packed];
    NSMutableData *entry=[NSMutableData dataWithLength:30]; put(entry,8,word(forced?0xC0000000:0));
    NSString *format=[handler isEqual:@"soun"] ? @"mp4a" : ([handler isEqual:@"subt"] ? @"wvtt" : @"tx3g");
    NSData *stsd=box(@"stsd",join(@[word(0),word(1),box(format,entry)]));
    NSData *stco=box(@"stco",join(@[word(0),word(1),word(123456)]));
    NSData *co64=box(@"co64",join(@[word(0),word(1),word(1),word(234567)]));
    NSMutableArray *media=[NSMutableArray arrayWithObjects:box(@"mdhd",md),box(@"hdlr",join(@[word(0),word(0),[handler dataUsingEncoding:NSASCIIStringEncoding],word(0),word(0),word(0)])),box(@"minf",box(@"stbl",join(@[stsd,stco,co64]))),nil];
    if(tag) [media addObject:box(@"elng",join(@[word(0),[tag dataUsingEncoding:NSUTF8StringEncoding],[NSData dataWithBytes:"\0" length:1]]))];
    NSMutableArray *parts=[NSMutableArray arrayWithObjects:box(@"tkhd",tk),box(@"mdia",join(media)),box(@"udta",box(@"name",[@"Subtitle name must survive" dataUsingEncoding:NSUTF8StringEncoding])),nil];
    NSMutableData *refs=[NSMutableData data]; for(NSNumber *reference in references) [refs appendData:word(reference.unsignedIntValue)];
    [parts addObject:box(@"tref",join(@[box(@"zzzz",word(99)),refs.length?box(@"forc",refs):[NSData data]]))];
    return box(@"trak",join(parts));
}
static NSData *movie(BOOL front, BOOL extended, BOOL version1, BOOL openEnded) {
    NSData *body=join(@[
        track(1,@"soun",@"eng",nil,1,YES,NO,@[],version1),
        track(5,@"sbtl",@"eng",@"en-US",0,YES,NO,@[],version1),
        track(4,@"sbtl",@"fra",@"fr-FR",3,YES,NO,@[],version1)
    ]);
    NSData *moov=box(@"moov",body);
    if(extended) { uint64_t size=CFSwapInt64HostToBig(body.length+16); moov=join(@[word(1),[@"moov" dataUsingEncoding:NSASCIIStringEncoding],[NSData dataWithBytes:&size length:8],body]); }
    NSData *payload=[@"PAYLOAD: video/audio/subtitle sample bytes and timing must remain intact." dataUsingEncoding:NSUTF8StringEncoding];
    NSData *mdat=box(@"mdat",payload);
    if(openEnded) mdat=join(@[word(0),[@"mdat" dataUsingEncoding:NSASCIIStringEncoding],payload]);
    return join(@[box(@"ftyp",[@"isom0000isom" dataUsingEncoding:NSASCIIStringEncoding]),front?moov:mdat,front?mdat:moov]);
}
static MZSubtitleFile *load(NSURL *url) {
    NSError *error=nil; MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:url error:&error];
    check(file!=nil,error.description); return file;
}
static void invalid(MZSubtitleFile *file, NSString *expected) {
    NSError *error=nil; check(![file validatePairings:&error] && [error.localizedDescription localizedCaseInsensitiveContainsString:expected],error.description ?: expected);
}
int main(int argc,const char **argv) { @autoreleasepool {
    NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    NSURL *source=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"source.mp4"]];
    for(NSNumber *front in @[@NO,@YES]) for(NSNumber *extended in @[@NO,@YES]) for(NSNumber *version in @[@NO,@YES]) {
        NSData *original=movie(front.boolValue,extended.boolValue,version.boolValue,front.boolValue);
        [original writeToURL:source atomically:YES];
        MZSubtitleFile *file=load(source); MZSubtitleTrack *regular=[file trackWithID:5], *forced=[file trackWithID:4];
        file.audioTracks[0].followsTrackID=regular.trackID;
        regular.forcedCompanionTrackID=4; invalid(file,@"companion must force all samples");
        NSError *error=nil; check([file matchCompanionSettingsForTrack:regular error:&error],error.description);
        check([file validatePairings:&error],error.description);
        check(regular.alternateGroup!=1 && regular.alternateGroup>0,@"subtitle group kept separate from audio");
        NSURL *paired=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        check(file.audioTracks.count==1 && file.audioTracks[0].trackID==1,@"audio track listed separately");
        check(file.audioTracks[0].followsTrackID==forced.trackID,@"Configure Pair redirects an existing regular-subtitle audio default");
        MZSubtitleFile *snapshot=[file snapshotWithEdits:&error]; check(snapshot!=nil,error.description);
        check([snapshot saveCopyToURL:paired error:&error],error.description);
        check([[NSData dataWithContentsOfURL:source] isEqual:original],@"original preserved after adding pair");
        MZSubtitleFile *reload=load(paired); check([reload validatePairings:&error],error.description);
        MZSubtitleTrack *r=[reload trackWithID:5], *f=[reload trackWithID:4];
        check(reload.audioTracks[0].followsTrackID==4,@"audio default follows the forced subtitle");
        check(r.forcedCompanionTrackID==4 && !r.forced && f.forced && r.enabled && !f.enabled,@"regular/forced roles and link survive reload");
        check([r.language isEqual:f.language] && [r.extendedLanguage isEqual:f.extendedLanguage] && r.alternateGroup==f.alternateGroup,@"language/tag/group survive reload");
        NSData *saved=[NSData dataWithContentsOfURL:paired];
        NSData *payload=[@"PAYLOAD: video/audio/subtitle sample bytes and timing must remain intact." dataUsingEncoding:NSUTF8StringEncoding];
        NSRange payloadRange=[original rangeOfData:payload options:0 range:NSMakeRange(0,original.length)];
        check([[saved subdataWithRange:payloadRange] isEqual:payload],@"media stays at its exact original offset");
        NSData *liveMovie=[reload valueForKey:@"movie"];
        for(NSData *preserved in @[box(@"zzzz",word(99)),box(@"stco",join(@[word(0),word(1),word(123456)])),box(@"co64",join(@[word(0),word(1),word(1),word(234567)]))])
            check([liveMovie rangeOfData:preserved options:0 range:NSMakeRange(0,liveMovie.length)].location!=NSNotFound,@"unknown references and stco/co64 unchanged");
        check([f.name isEqual:forced.name],@"track names preserved");
        reload.audioTracks[0].followsTrackID=0;
        r.forcedCompanionTrackID=0;
        NSURL *removed=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        check([reload saveCopyToURL:removed error:&error],error.description);
        check(load(removed).audioTracks[0].followsTrackID==0,@"audio default can be cleared");
        check([load(removed) trackWithID:5].forcedCompanionTrackID==0,@"companion can be removed");
        // Invalid pairings never produce an output file.
        regular.forcedCompanionTrackID=5; invalid(file,@"own forced companion");
        NSURL *badOut=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
        check(![file saveCopyToURL:badOut error:&error] && ![[NSFileManager defaultManager] fileExistsAtPath:badOut.path],@"invalid pairing fails before saving");
        regular.forcedCompanionTrackID=123; invalid(file,@"missing"); regular.forcedCompanionTrackID=4;
        forced.forcedCompanionTrackID=5; invalid(file,@"chains and cycles"); forced.forcedCompanionTrackID=0;
        forced.language=@"fra"; invalid(file,@"language codes"); forced.language=regular.language;
        forced.extendedLanguage=@"fr-FR"; invalid(file,@"language tags"); forced.extendedLanguage=regular.extendedLanguage;
        forced.alternateGroup=0; invalid(file,@"nonzero alternate group"); forced.alternateGroup=regular.alternateGroup;
        forced.enabled=YES; invalid(file,@"enable exactly one"); forced.enabled=NO;
        regular.enabled=NO; invalid(file,@"enable exactly one"); regular.enabled=YES;
        regular.alternateGroup=forced.alternateGroup=1; invalid(file,@"shared with audio");
        check([file matchCompanionSettingsForTrack:regular error:&error] && [file validatePairings:&error],@"Configure Pair repairs invalid settings");
        regular.companionReferenceCount=2; invalid(file,@"multiple forced companions");
    }
    // Existing references are read and can be replaced without growing metadata.
    NSData *existing=box(@"moov",join(@[track(5,@"sbtl",@"eng",nil,2,YES,NO,@[@4],NO),track(4,@"sbtl",@"eng",nil,2,NO,YES,@[],NO),track(6,@"sbtl",@"eng",nil,2,NO,YES,@[],NO)]));
    [existing writeToURL:source atomically:YES]; MZSubtitleFile *file=load(source);
    check([file trackWithID:5].forcedCompanionTrackID==4,@"read an existing forced reference");
    [file trackWithID:5].forcedCompanionTrackID=6;
    NSURL *replaced=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"replaced.mp4"]]; NSError *error=nil;
    check([file saveCopyToURL:replaced error:&error],error.description);
    check([NSData dataWithContentsOfURL:replaced].length==existing.length && [load(replaced) trackWithID:5].forcedCompanionTrackID==6,@"replace reference without changing offsets or file size");
    NSMutableData *changed=[NSMutableData dataWithData:existing]; [changed appendData:box(@"free",word(0))];
    [changed writeToURL:source atomically:YES];
    check(![file snapshotWithEdits:&error] && [error.localizedDescription containsString:@"source changed"],@"snapshot refuses external source changes");
    NSData *multiple=box(@"moov",join(@[track(5,@"sbtl",@"eng",nil,2,YES,NO,@[@4,@6],NO),track(4,@"sbtl",@"eng",nil,2,NO,YES,@[],NO),track(6,@"sbtl",@"eng",nil,2,NO,YES,@[],NO)]));
    [multiple writeToURL:source atomically:YES]; file=load(source); invalid(file,@"multiple forced companions");
    [file trackWithID:5].forcedCompanionTrackID=4;
    NSURL *single=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"single.mp4"]];
    check([file saveCopyToURL:single error:&error] && [load(single) trackWithID:5].companionReferenceCount==1,@"multiple existing references repaired explicitly");
    [box(@"moov",track(5,@"sbtl",@"eng",nil,2,YES,NO,@[@0],NO)) writeToURL:source atomically:YES];
    file=load(source); invalid(file,@"invalid zero");
    [file trackWithID:5].forcedCompanionTrackID=0; check([file validatePairings:&error],@"None clears invalid zero reference");
    NSData *unsupported=box(@"moov",join(@[track(5,@"sbtl",@"eng",nil,2,YES,NO,@[@4],NO),track(4,@"subt",@"eng",nil,2,NO,YES,@[],NO)]));
    [unsupported writeToURL:source atomically:YES]; file=load(source); invalid(file,@"only for editable tx3g");
    NSMutableData *zeroMoov=[NSMutableData dataWithData:movie(NO,NO,NO,NO)];
    NSRange moovType=[zeroMoov rangeOfData:[@"moov" dataUsingEncoding:NSASCIIStringEncoding] options:0 range:NSMakeRange(0,zeroMoov.length)];
    put(zeroMoov,moovType.location-4,word(0)); [zeroMoov writeToURL:source atomically:YES];
    file=load(source); [file trackWithID:5].forcedCompanionTrackID=4;
    check([file matchCompanionSettingsForTrack:[file trackWithID:5] error:&error],error.description);
    NSURL *zeroOut=[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"zero-moov.mp4"]];
    check([file saveCopyToURL:zeroOut error:&error] && [load(zeroOut) validatePairings:&error],@"zero-sized terminal movie atom handled during append");
    if(argc>1) {
        NSURL *real=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]]; MZSubtitleFile *realFile=load(real);
        check(realFile.tracks.count==2,@"genuine media has two subtitle tracks");
        MZSubtitleTrack *regular=realFile.tracks[0], *forced=realFile.tracks[1];
        regular.forcedCompanionTrackID=forced.trackID;
        check([realFile matchCompanionSettingsForTrack:regular error:&error],error.description);
        check(realFile.audioTracks.count==2,@"genuine media has two audio tracks");
        MZSubtitleAudioTrack *audio=realFile.audioTracks[1];
        audio.followsTrackID=forced.trackID;
        NSURL *out=[NSURL fileURLWithPath:[real.path stringByAppendingString:@".paired.mp4"]];
        check([realFile saveCopyToURL:out error:&error],error.description);
        check([load(out) validatePairings:&error],error.description);
        AVURLAsset *asset=[AVURLAsset URLAssetWithURL:out options:nil];
        AVAssetTrack *full=[asset trackWithTrackID:regular.trackID], *companion=[asset trackWithTrackID:forced.trackID];
        check([companion hasMediaCharacteristic:AVMediaCharacteristicContainsOnlyForcedSubtitles],@"AVFoundation recognizes the forced-only track");
        check(![full hasMediaCharacteristic:AVMediaCharacteristicContainsOnlyForcedSubtitles],@"AVFoundation recognizes the regular track");
        check([full associatedTracksOfType:AVTrackAssociationTypeForcedSubtitlesOnly].firstObject.trackID==forced.trackID,@"AVFoundation resolves regular → forced");
        AVAssetTrack *sound=[asset trackWithTrackID:audio.trackID];
        check([sound associatedTracksOfType:AVTrackAssociationTypeSelectionFollower].firstObject.trackID==forced.trackID,@"AVFoundation resolves audio → forced");
        check(![[asset trackWithTrackID:realFile.audioTracks[0].trackID] associatedTracksOfType:AVTrackAssociationTypeSelectionFollower].count,@"other audio remains unlinked");
    }
    [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
    puts("Subtitle pairing tests passed (add/read/replace/remove links, languages, groups, enabled tracks, malformed pairings, media offsets).");
} return 0; }
