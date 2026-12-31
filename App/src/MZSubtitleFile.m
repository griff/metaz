#import "MZSubtitleFile.h"

static uint32_t MZRead32(NSData *data, NSUInteger offset) {
    uint32_t value; [data getBytes:&value range:NSMakeRange(offset, 4)];
    return CFSwapInt32BigToHost(value);
}
static uint64_t MZRead64(NSData *data, NSUInteger offset) {
    uint64_t value; [data getBytes:&value range:NSMakeRange(offset, 8)];
    return CFSwapInt64BigToHost(value);
}
static NSError *MZSubtitleError(NSString *message) {
    return [NSError errorWithDomain:@"MetaZ.Subtitles" code:1
        userInfo:@{NSLocalizedDescriptionKey: message}];
}
static uint16_t MZRead16(NSData *data, NSUInteger offset) {
    uint16_t value; [data getBytes:&value range:NSMakeRange(offset,2)];
    return CFSwapInt16BigToHost(value);
}
static void MZWrite32(NSMutableData *data, NSUInteger offset, uint32_t value) {
    value=CFSwapInt32HostToBig(value); [data replaceBytesInRange:NSMakeRange(offset,4) withBytes:&value];
}
static void MZWrite16(NSMutableData *data, NSUInteger offset, uint16_t value) {
    value=CFSwapInt16HostToBig(value); [data replaceBytesInRange:NSMakeRange(offset,2) withBytes:&value];
}

// All offsets are checked before reads, including extended and parent-relative boxes.
static NSArray *MZBoxes(NSData *data, NSRange parent) {
    NSMutableArray *boxes = [NSMutableArray array];
    NSUInteger end = NSMaxRange(parent), pos = parent.location;
    if(end > data.length) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 bounds." userInfo:nil];
    while(pos < end) {
        if(end - pos < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 box." userInfo:nil];
        uint64_t size = MZRead32(data, pos);
        NSUInteger header = 8;
        if(size == 1) {
            if(end-pos < 16) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated extended MP4 box." userInfo:nil];
            size = MZRead64(data, pos+8); header = 16;
        } else if(size == 0) size = end-pos;
        if(size < header || size > end-pos) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 box size." userInfo:nil];
        NSString *type = [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(pos+4,4)] encoding:NSISOLatin1StringEncoding];
        [boxes addObject:@{@"type":type, @"start":@(pos), @"payload":@(pos+header), @"end":@(pos+(NSUInteger)size)}];
        pos += (NSUInteger)size;
    }
    return boxes;
}
static NSRange MZPayload(NSDictionary *box) {
    NSUInteger start = [box[@"payload"] unsignedIntegerValue];
    return NSMakeRange(start, [box[@"end"] unsignedIntegerValue]-start);
}
static NSDictionary *MZChild(NSData *data, NSDictionary *parent, NSString *type) {
    for(NSDictionary *box in MZBoxes(data, MZPayload(parent)))
        if([box[@"type"] isEqual:type]) return box;
    return nil;
}
static NSData *MZBoxData(NSData *data, NSDictionary *box) {
    NSUInteger start=[box[@"start"] unsignedIntegerValue];
    NSRange range=NSMakeRange(start,[box[@"end"] unsignedIntegerValue]-start);
    if(MZRead32(data,start)==0) {
        NSMutableData *copy=[NSMutableData dataWithData:[data subdataWithRange:range]];
        MZWrite32(copy,0,(uint32_t)copy.length); return copy;
    }
    return [data subdataWithRange:range];
}
static NSData *MZAtom(NSString *type, NSData *payload) {
    NSMutableData *result=[NSMutableData dataWithLength:8];
    MZWrite32(result,0,(uint32_t)payload.length+8);
    [result replaceBytesInRange:NSMakeRange(4,4) withBytes:[type dataUsingEncoding:NSISOLatin1StringEncoding].bytes];
    [result appendData:payload]; return result;
}
static NSData *MZRebox(NSData *data, NSDictionary *box, NSArray *children) {
    NSUInteger start=[box[@"start"] unsignedIntegerValue], header=[box[@"payload"] unsignedIntegerValue]-start;
    NSMutableData *result=[NSMutableData dataWithData:[data subdataWithRange:NSMakeRange(start,header)]];
    for(NSData *child in children) [result appendData:child];
    if(header==16) {
        uint64_t size=CFSwapInt64HostToBig(result.length); MZWrite32(result,0,1);
        [result replaceBytesInRange:NSMakeRange(8,8) withBytes:&size];
    } else MZWrite32(result,0,(uint32_t)result.length);
    return result;
}

static NSString *MZSubtitleName(NSData *data, NSRange range) {
    if(!range.length) return nil;
    // Names are small metadata strings; cap decoding even for an oversized field.
    range.length=MIN(range.length,16384);
    const uint8_t *bytes=(const uint8_t *)data.bytes+range.location;
    BOOL utf16=range.length>=2 && ((bytes[0]==0xFE && bytes[1]==0xFF) || (bytes[0]==0xFF && bytes[1]==0xFE));
    NSUInteger length=0;
    if(utf16) {
        length=2;
        while(length+1<range.length && (bytes[length] || bytes[length+1])) length+=2;
    } else while(length<range.length && bytes[length]) length++;
    NSData *text=[data subdataWithRange:NSMakeRange(range.location,length)];
    NSString *name=[[NSString alloc] initWithData:text encoding:utf16 ? NSUTF16StringEncoding : NSUTF8StringEncoding];
    if(!name && !utf16) name=[[NSString alloc] initWithData:text encoding:NSMacOSRomanStringEncoding];
    name=[name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return name.length ? name : nil;
}
static NSString *MZTrackName(NSData *data, NSDictionary *track, NSDictionary *hdlr) {
    NSDictionary *udta=MZChild(data,track,@"udta");
    if(udta) {
        // QuickTime track names have reserved/language fields before the string.
        NSDictionary *tnam=MZChild(data,udta,@"tnam");
        if(tnam && MZPayload(tnam).length>6) {
            NSRange range=MZPayload(tnam); range.location+=6; range.length-=6;
            NSString *name=MZSubtitleName(data,range);
            if(name) return name;
        }
        // MP4v2/Subler-style track names are stored as raw UTF-8 in udta.name.
        NSDictionary *nameAtom=MZChild(data,udta,@"name");
        if(nameAtom) {
            NSString *name=MZSubtitleName(data,MZPayload(nameAtom));
            if(name) return name;
        }
    }
    // Muxers also commonly put a human-readable label in the media handler.
    if(hdlr && MZPayload(hdlr).length>24) {
        NSRange range=MZPayload(hdlr); range.location+=24; range.length-=24;
        if(MZRead32(data,MZPayload(hdlr).location+4)==0x6D686C72) {
            // Legacy QuickTime mhlr handlers use a Pascal string.
            uint8_t length=0; [data getBytes:&length range:NSMakeRange(range.location,1)];
            range.location++; range.length=MIN((NSUInteger)length,range.length-1);
        }
        return MZSubtitleName(data,range);
    }
    return nil;
}

// forc belongs to the regular subtitle; folw belongs to the audio track.
static NSArray *MZReferenceIDs(NSData *data, NSDictionary *track, NSString *type) {
    NSMutableArray *ids=[NSMutableArray array];
    for(NSDictionary *child in MZBoxes(data,MZPayload(track))) {
        if(![child[@"type"] isEqual:@"tref"]) continue;
        for(NSDictionary *ref in MZBoxes(data,MZPayload(child))) {
            if(![ref[@"type"] isEqual:type]) continue;
            NSRange range=MZPayload(ref);
            if(range.length%4) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid track reference length." userInfo:nil];
            for(NSUInteger pos=range.location;pos<NSMaxRange(range);pos+=4) [ids addObject:@(MZRead32(data,pos))];
        }
    }
    return ids;
}

static NSData *MZUpdatedReferences(NSData *data, NSDictionary *track, NSString *type, uint32_t target) {
    NSMutableData *references=[NSMutableData data];
    for(NSDictionary *child in MZBoxes(data,MZPayload(track))) {
        if(![child[@"type"] isEqual:@"tref"]) continue;
        for(NSDictionary *ref in MZBoxes(data,MZPayload(child))) {
            if(![ref[@"type"] isEqual:type]) [references appendData:MZBoxData(data,ref)];
        }
    }
    if(target) {
        NSMutableData *identifier=[NSMutableData dataWithLength:4];
        MZWrite32(identifier,0,target);
        [references appendData:MZAtom(type,identifier)];
    }
    return references.length ? MZAtom(@"tref",references) : [NSData data];
}

@implementation MZSubtitleAudioTrack
@end

@interface MZSubtitleTrack ()
- (id)initWithForcedMode:(MZSubtitleForcedMode)mode hasForcedSamples:(BOOL)some;
@property(nonatomic, readonly) BOOL forcedModeEdited;
@end

static uint32_t MZForcedDisplayFlags(MZSubtitleForcedMode mode) {
    if(mode==MZSubtitleForcedAll) return 0xC0000000;
    if(mode==MZSubtitleForcedSome) return 0x40000000;
    return 0;
}

@implementation MZSubtitleTrack
@synthesize trackID, language, name, format, unsupportedReason, flagOffsets;
@synthesize forcedCompanionTrackID, companionReferenceCount, alternateGroup, enabled, extendedLanguage;
- (id)initWithForcedMode:(MZSubtitleForcedMode)mode hasForcedSamples:(BOOL)some {
    if((self=[super init])) {
        _forcedMode=mode;
        _hasForcedSamples=some;
    }
    return self;
}
- (void)setForcedMode:(MZSubtitleForcedMode)mode {
    if(mode==MZSubtitleForcedMixed) return;
    _forcedMode=mode;
    _forcedModeEdited=YES;
}
- (BOOL)forced { return _forcedMode==MZSubtitleForcedAll; }
- (void)setForced:(BOOL)value { self.forcedMode=value ? MZSubtitleForcedAll : MZSubtitleForcedNone; }
- (void)setForcedCompanionTrackID:(uint32_t)value {
    forcedCompanionTrackID=value; companionReferenceCount=value ? 1 : 0;
}
- (BOOL)editable { return flagOffsets.count>0 && unsupportedReason.length==0; }
@end

@implementation MZSubtitleFile {
    NSURL *_url;
    NSArray *_tracks;
    NSData *_movie;
    unsigned long long _movieOffset;
    NSDictionary *_attributes;
    NSDictionary *_trackInfo;
    NSArray *_headers;
    NSNumber *_openEndedOffset;
    uint64_t _openEndedSize;
}
@synthesize url = _url, tracks = _tracks;
- (MZSubtitleTrack *)trackWithID:(uint32_t)identifier {
    for(MZSubtitleTrack *track in _tracks) if(track.trackID==identifier) return track;
    return nil;
}
- (BOOL)fail:(NSString *)message error:(NSError **)error {
    if(error) *error=MZSubtitleError(message); return NO;
}
- (BOOL)validLanguage:(NSString *)language {
    return language.length==3 && [language rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz"] invertedSet]].location==NSNotFound;
}
- (BOOL)validatePairings:(NSError **)error {
    for(MZSubtitleAudioTrack *audio in _audioTracks) {
        NSArray *original=_trackInfo[@(audio.trackID)][@"references"];
        if(audio.followsTrackID!=[original.firstObject unsignedIntValue] && audio.followsTrackID &&
           ![self trackWithID:audio.followsTrackID].editable)
            return [self fail:@"Choose an editable subtitle as the audio track’s default." error:error];
    }
    for(MZSubtitleTrack *track in _tracks) {
        if(!track.editable) continue;
        NSDictionary *original=_trackInfo[@(track.trackID)];
        if(![track.language isEqual:original[@"language"]] && ![self validLanguage:track.language])
            return [self fail:@"Language must be a three-letter lowercase ISO 639 code, such as eng." error:error];
        if(track.alternateGroup<0) return [self fail:@"Alternate group must be between 0 and 32767." error:error];
        NSString *tag=track.extendedLanguage ?: @"";
        if(![tag isEqual:original[@"extendedLanguage"]] && tag.length &&
           [tag rangeOfString:@"^[A-Za-z]{1,8}(-[A-Za-z0-9]{1,8})*$" options:NSRegularExpressionSearch].location==NSNotFound)
            return [self fail:@"The extended language tag must be a language tag such as en-US, or empty." error:error];
        if(track.companionReferenceCount>1)
            return [self fail:[NSString stringWithFormat:@"Track %u has multiple forced companions. Choose one companion or None.",track.trackID] error:error];
        if(track.companionReferenceCount && !track.forcedCompanionTrackID)
            return [self fail:[NSString stringWithFormat:@"Track %u has an invalid zero forced-companion reference. Choose None to remove it.",track.trackID] error:error];
        if(!track.forcedCompanionTrackID) continue;
        MZSubtitleTrack *companion=[self trackWithID:track.forcedCompanionTrackID];
        NSString *pair=[NSString stringWithFormat:@"Tracks %u → %u",track.trackID,track.forcedCompanionTrackID];
        if(companion==track) return [self fail:@"A subtitle track cannot be its own forced companion." error:error];
        if(!companion) return [self fail:[pair stringByAppendingString:@": the forced companion is missing or is not a subtitle track."] error:error];
        if(!companion.editable) return [self fail:[pair stringByAppendingString:@": forced pairing is supported only for editable tx3g subtitle tracks."] error:error];
        if(companion.forcedCompanionTrackID) return [self fail:[pair stringByAppendingString:@": a forced companion cannot also reference another companion (chains and cycles are not allowed)."] error:error];
        if(track.forced || !companion.forced) return [self fail:[pair stringByAppendingString:@": the regular track must not force all samples, and the companion must force all samples. Use Configure Pair."] error:error];
        if(![self validLanguage:track.language] || [track.language isEqual:@"und"] || ![track.language isEqual:companion.language])
            return [self fail:[pair stringByAppendingString:@": set matching, specified language codes. Use Configure Pair to copy the regular track's language."] error:error];
        if([(track.extendedLanguage ?: @"") caseInsensitiveCompare:(companion.extendedLanguage ?: @"")]!=NSOrderedSame)
            return [self fail:[pair stringByAppendingString:@": extended language tags do not match. Use Configure Pair."] error:error];
        if(track.alternateGroup<=0 || track.alternateGroup!=companion.alternateGroup)
            return [self fail:[pair stringByAppendingString:@": both tracks need the same nonzero alternate group. Use Configure Pair."] error:error];
        NSUInteger enabledCount=0;
        for(NSDictionary *header in _headers) {
            MZSubtitleTrack *other=[self trackWithID:[header[@"id"] unsignedIntValue]];
            int16_t group=other.editable ? other.alternateGroup : [header[@"group"] shortValue];
            if(group!=track.alternateGroup) continue;
            if(!other) return [self fail:[pair stringByAppendingString:@": the subtitle group is shared with audio, video, or chapters. Use Configure Pair to choose a separate group."] error:error];
            enabledCount+=(other.editable ? other.enabled : [header[@"enabled"] boolValue]);
        }
        for(MZSubtitleTrack *other in _tracks) if(other.editable && other.alternateGroup!=track.alternateGroup)
            return [self fail:@"Editable subtitle tracks must share one alternate group. Use Configure Pair to align the subtitle group." error:error];
        if(enabledCount!=1 || companion.enabled)
            return [self fail:[pair stringByAppendingString:@": enable exactly one regular subtitle in the group and disable the forced companion. Use Configure Pair."] error:error];
    }
    return YES;
}
- (BOOL)matchCompanionSettingsForTrack:(MZSubtitleTrack *)track error:(NSError **)error {
    MZSubtitleTrack *companion=[self trackWithID:track.forcedCompanionTrackID];
    if(!track.editable || !companion.editable || companion==track || companion.forcedCompanionTrackID)
        return [self fail:@"Choose a different editable subtitle track with no companion of its own." error:error];
    if(![self validLanguage:track.language] || [track.language isEqual:@"und"])
        return [self fail:@"Set the regular subtitle's three-letter language code before configuring the pair." error:error];
    int16_t group=track.alternateGroup;
    NSMutableSet *reserved=[NSMutableSet set];
    for(NSDictionary *header in _headers) {
        MZSubtitleTrack *other=[self trackWithID:[header[@"id"] unsignedIntValue]];
        if(!other.editable) [reserved addObject:header[@"group"]];
    }
    if(group<=0 || [reserved containsObject:@(group)]) {
        NSInteger candidate=1;
        while(candidate<=INT16_MAX && [reserved containsObject:@(candidate)]) candidate++;
        if(candidate>INT16_MAX) return [self fail:@"No separate subtitle alternate group is available." error:error];
        group=(int16_t)candidate;
    }
    // This button explicitly normalizes the editable subtitle alternate group.
    for(MZSubtitleTrack *other in _tracks) if(other.editable) {
        other.alternateGroup=group; other.enabled=other==track;
    }
    companion.language=track.language; companion.extendedLanguage=track.extendedLanguage;
    companion.forced=YES;
    if(track.forced) track.forced=NO;
    // Audio defaults for a pair point directly to its forced-only member.
    for(MZSubtitleAudioTrack *audio in _audioTracks)
        if(audio.followsTrackID && audio.followsTrackID==track.trackID) audio.followsTrackID=companion.trackID;
    return YES;
}
- (NSUInteger)editableTrackCount {
    NSUInteger count=0;
    for(MZSubtitleTrack *track in _tracks) if(track.editable) count++;
    return count;
}

- (id)initWithURL:(NSURL *)url error:(NSError **)error {
    self = [super init];
    if(!self) return nil;
    @try {
        _url = [url copy];
        _attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:error];
        if(!_attributes) {  return nil; }
        NSFileHandle *handle = [NSFileHandle fileHandleForReadingFromURL:url error:error];
        if(!handle) {  return nil; }
        @try {
            unsigned long long length = [handle seekToEndOfFile], pos = 0;
            while(pos < length) {
                if(length-pos < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 header." userInfo:nil];
                [handle seekToFileOffset:pos];
                NSData *head = [handle readDataOfLength:(NSUInteger)MIN(16, length-pos)];
                if(head.length < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Cannot read MP4 header." userInfo:nil];
                uint64_t size = MZRead32(head,0), header = 8; BOOL openEnded=size==0;
                if(size == 1) {
                    if(head.length < 16) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated MP4 header." userInfo:nil];
                    size = MZRead64(head,8); header=16;
                } else if(size == 0) size=length-pos;
                if(size < header || size > length-pos) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid MP4 size." userInfo:nil];
                uint32_t type = MZRead32(head,4);
                if(openEnded && type!=0x6D6F6F76) { _openEndedOffset=@(pos); _openEndedSize=size; }
                if(type == 0x6D6F6F66) @throw [NSException exceptionWithName:@"MP4" reason:@"Fragmented MP4 files are not supported by the subtitle editor." userInfo:nil];
                if(type == 0x6D6F6F76) {
                    if(_movie || size > 64*1024*1024) @throw [NSException exceptionWithName:@"MP4" reason:@"Unsupported duplicate or oversized movie box." userInfo:nil];
                    [handle seekToFileOffset:pos]; _movie = [handle readDataOfLength:(NSUInteger)size]; _movieOffset=pos;
                    if(_movie.length != size) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated movie box." userInfo:nil];
                }
                pos += size;
            }
        } @finally { [handle closeFile]; }
        if(!_movie) @throw [NSException exceptionWithName:@"MP4" reason:@"No MP4 movie metadata found." userInfo:nil];
        NSDictionary *root = [MZBoxes(_movie, NSMakeRange(0,_movie.length)) firstObject];
        if(MZChild(_movie,root,@"mvex")) @throw [NSException exceptionWithName:@"MP4" reason:@"Fragmented MP4 files are not supported by the subtitle editor." userInfo:nil];
        NSMutableArray *tracks = [NSMutableArray array];
        NSMutableArray *audioTracks=[NSMutableArray array];
        NSMutableDictionary *trackInfo=[NSMutableDictionary dictionary];
        NSMutableArray *headers=[NSMutableArray array];
        // QuickTime chapters are text tracks too, but are not subtitles.
        NSMutableSet *chapterIDs=[NSMutableSet set];
        for(NSDictionary *track in MZBoxes(_movie,MZPayload(root))) {
            if(![track[@"type"] isEqual:@"trak"]) continue;
            NSDictionary *tkhd=MZChild(_movie,track,@"tkhd");
            if(tkhd && MZPayload(tkhd).length>=4) {
                NSRange tk=MZPayload(tkhd); uint8_t version=((const uint8_t *)_movie.bytes)[tk.location];
                NSUInteger idOffset=version==1 ? 20 : 12, groupOffset=version==1 ? 46 : 34;
                if(version<=1 && tk.length>=idOffset+4) {
                    uint32_t identifier=MZRead32(_movie,tk.location+idOffset);
                    for(NSDictionary *header in headers)
                        if([header[@"id"] unsignedIntValue]==identifier)
                            @throw [NSException exceptionWithName:@"MP4" reason:@"Duplicate track IDs are not supported." userInfo:nil];
                    [headers addObject:@{@"id":@(identifier),@"start":track[@"start"],
                        @"group":@(tk.length>=groupOffset+2 ? (int16_t)MZRead16(_movie,tk.location+groupOffset) : 0),
                        @"groupOffset":@(tk.length>=groupOffset+2 ? tk.location+groupOffset : NSNotFound),
                        @"enabled":@((MZRead32(_movie,tk.location)&1)!=0)}];
                }
            }
            NSDictionary *tref=MZChild(_movie,track,@"tref");
            NSDictionary *chap=tref ? MZChild(_movie,tref,@"chap") : nil;
            if(!chap) continue;
            NSRange refs=MZPayload(chap);
            if(refs.length%4) @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid chapter references." userInfo:nil];
            for(NSUInteger pos=refs.location;pos<NSMaxRange(refs);pos+=4)
                [chapterIDs addObject:@(MZRead32(_movie,pos))];
        }
        for(NSDictionary *track in MZBoxes(_movie,MZPayload(root))) {
            if(![track[@"type"] isEqual:@"trak"]) continue;
            NSDictionary *mdia=MZChild(_movie,track,@"mdia");
            if(!mdia) continue;
            NSDictionary *minf=MZChild(_movie,mdia,@"minf");
            NSDictionary *stbl=minf ? MZChild(_movie,minf,@"stbl") : nil;
            NSDictionary *stsd=stbl ? MZChild(_movie,stbl,@"stsd") : nil;
            NSArray *descriptions=@[];
            if(stsd) {
                if(MZPayload(stsd).length < 8) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated sample descriptions." userInfo:nil];
                NSRange entries=MZPayload(stsd); entries.location+=8; entries.length-=8;
                descriptions=MZBoxes(_movie,entries);
                if(descriptions.count != MZRead32(_movie,MZPayload(stsd).location+4))
                    @throw [NSException exceptionWithName:@"MP4" reason:@"Invalid sample-description count." userInfo:nil];
            }
            NSDictionary *hdlr=MZChild(_movie,mdia,@"hdlr");
            NSString *handler=@"";
            if(hdlr && MZPayload(hdlr).length>=12)
                handler=[[NSString alloc] initWithData:[_movie subdataWithRange:NSMakeRange(MZPayload(hdlr).location+8,4)] encoding:NSISOLatin1StringEncoding];
            BOOL subtitle=[@[@"sbtl",@"subt",@"text",@"clcp"] containsObject:handler];
            NSMutableOrderedSet *formats=[NSMutableOrderedSet orderedSet];
            for(NSDictionary *sample in descriptions) {
                NSString *type=sample[@"type"];
                [formats addObject:type];
                subtitle |= [@[@"tx3g",@"text",@"wvtt",@"stpp",@"c608",@"c708",@"subp"] containsObject:type];
            }
            BOOL audio=[handler isEqual:@"soun"];
            if(!subtitle && !audio) continue;
            NSMutableArray *offsets=[NSMutableArray array];
            MZSubtitleForcedMode mode=MZSubtitleForcedNone;
            BOOL some=NO;
            for(NSDictionary *sample in descriptions) {
                if(![sample[@"type"] isEqual:@"tx3g"]) continue;
                NSRange payload=MZPayload(sample);
                if(payload.length < 30) @throw [NSException exceptionWithName:@"MP4" reason:@"Truncated timed-text description." userInfo:nil];
                NSUInteger offset=payload.location+8;
                uint32_t flags=MZRead32(_movie,offset);
                some |= (flags & 0x40000000)!=0;
                MZSubtitleForcedMode sampleMode=(flags & 0x80000000) ? MZSubtitleForcedAll :
                    ((flags & 0x40000000) ? MZSubtitleForcedSome : MZSubtitleForcedNone);
                mode=offsets.count && mode!=sampleMode ? MZSubtitleForcedMixed : sampleMode;
                [offsets addObject:@(offset)];
            }
            NSDictionary *tkhd=MZChild(_movie,track,@"tkhd"), *mdhd=MZChild(_movie,mdia,@"mdhd");
            if(!tkhd || !mdhd) continue;
            NSRange tk=MZPayload(tkhd), md=MZPayload(mdhd);
            if(tk.length < 1 || md.length < 1) continue;
            unsigned char tv=0,mv=0;
            [_movie getBytes:&tv range:NSMakeRange(tk.location,1)]; [_movie getBytes:&mv range:NSMakeRange(md.location,1)];
            if(tv > 1 || mv > 1) continue;
            NSUInteger idOffset=tv==1 ? 20:12, langOffset=mv==1 ? 32:20;
            if(tk.length < idOffset+4 || md.length < langOffset+2) continue;
            uint16_t lang; [_movie getBytes:&lang range:NSMakeRange(md.location+langOffset,2)]; lang=CFSwapInt16BigToHost(lang);
            char letters[4]={((lang>>10)&31)+0x60,((lang>>5)&31)+0x60,(lang&31)+0x60,0};
            uint32_t identifier=MZRead32(_movie,tk.location+idOffset);
            if([chapterIDs containsObject:@(identifier)]) continue;
            if(audio) {
                MZSubtitleAudioTrack *sound=[[MZSubtitleAudioTrack alloc] init];
                sound.trackID=identifier;
                sound.name=MZTrackName(_movie,track,hdlr);
                sound.language=[NSString stringWithUTF8String:letters];
                NSArray *ids=MZReferenceIDs(_movie,track,@"folw");
                sound.followsTrackID=[ids.firstObject unsignedIntValue];
                trackInfo[@(identifier)]=@{@"box":track,@"references":ids};
                [audioTracks addObject:sound];
                continue;
            }
            MZSubtitleTrack *item=[[MZSubtitleTrack alloc] initWithForcedMode:mode hasForcedSamples:some];
            item.trackID=identifier; item.language=[NSString stringWithUTF8String:letters];
            item.name=MZTrackName(_movie,track,hdlr);
            item.format=formats.count ? [[formats array] componentsJoinedByString:@", "] : @"Unknown";
            if(!descriptions.count) item.unsupportedReason=@"Missing subtitle format information.";
            else if(formats.count>1) item.unsupportedReason=@"Mixed subtitle formats cannot be edited.";
            else if(!offsets.count) {
                if([@[@"subp",@"dvds",@"pgss"] containsObject:formats.firstObject])
                    item.unsupportedReason=@"Bitmap subtitle forced flags are not supported.";
                else if([@[@"c608",@"c708"] containsObject:formats.firstObject] || [handler isEqual:@"clcp"])
                    item.unsupportedReason=@"Closed-caption forced flags are not supported.";
                else item.unsupportedReason=@"Forced flags can only be edited for tx3g timed text.";
            }
            item.flagOffsets=offsets;
            NSDictionary *header=nil;
            for(NSDictionary *candidate in headers) if([candidate[@"id"] unsignedIntValue]==item.trackID) { header=candidate; break; }
            item.alternateGroup=[header[@"group"] shortValue]; item.enabled=[header[@"enabled"] boolValue];
            NSDictionary *elng=MZChild(_movie,mdia,@"elng");
            if(elng && MZPayload(elng).length>4) {
                NSRange tag=MZPayload(elng); tag.location+=4; tag.length-=4;
                item.extendedLanguage=MZSubtitleName(_movie,tag);
            }
            NSArray *forcedIDs=MZReferenceIDs(_movie,track,@"forc");
            item.forcedCompanionTrackID=[forcedIDs.firstObject unsignedIntValue]; item.companionReferenceCount=forcedIDs.count;
            trackInfo[@(item.trackID)]=@{@"box":track,@"header":header,@"tkhd":tkhd,
                @"languageOffset":@(md.location+langOffset),@"language":item.language,
                @"extendedLanguage":item.extendedLanguage ?: @"",@"references":forcedIDs};
            [tracks addObject:item];
        }
        _tracks=[tracks copy]; _audioTracks=[audioTracks copy]; _trackInfo=[trackInfo copy]; _headers=[headers copy];
    } @catch(NSException *exception) {
        if(error) *error=MZSubtitleError(exception.reason);
         return nil;
    }
    return self;
}

- (NSData *)updatedMovie {
    NSMutableData *data=[NSMutableData dataWithData:_movie];
    for(MZSubtitleTrack *track in _tracks) {
        if(!track.editable) continue;
        NSDictionary *info=_trackInfo[@(track.trackID)], *header=info[@"header"];
        if(track.forcedModeEdited) {
            uint32_t forcedFlags=MZForcedDisplayFlags(track.forcedMode);
            for(NSNumber *offset in track.flagOffsets) {
                uint32_t flags=MZRead32(_movie,offset.unsignedIntegerValue);
                MZWrite32(data,offset.unsignedIntegerValue,(flags & ~0xC0000000u) | forcedFlags);
            }
        }
        if(![track.language isEqual:info[@"language"]]) {
            uint16_t language=0;
            for(NSUInteger i=0;i<3;i++) language=(language<<5)|([track.language characterAtIndex:i]-0x60);
            MZWrite16(data,[info[@"languageOffset"] unsignedIntegerValue],language);
        }
        if(track.alternateGroup!=[header[@"group"] shortValue]) {
            NSUInteger offset=[header[@"groupOffset"] unsignedIntegerValue];
            if(offset==NSNotFound) @throw [NSException exceptionWithName:@"MP4" reason:@"The track header is too short to edit its alternate group." userInfo:nil];
            MZWrite16(data,offset,(uint16_t)track.alternateGroup);
        }
        if(track.enabled!=[header[@"enabled"] boolValue]) {
            NSUInteger offset=MZPayload(info[@"tkhd"]).location; uint32_t flags=MZRead32(data,offset);
            MZWrite32(data,offset,track.enabled ? flags|1 : flags&~1);
        }
    }
    NSMutableDictionary *referenceEdits=[NSMutableDictionary dictionary], *tagEdits=[NSMutableDictionary dictionary];
    for(MZSubtitleTrack *track in _tracks) if(track.editable) {
        NSDictionary *info=_trackInfo[@(track.trackID)], *box=info[@"box"];
        NSArray *ids=info[@"references"];
        if(track.forcedCompanionTrackID!=[ids.firstObject unsignedIntValue] || track.companionReferenceCount!=ids.count)
            referenceEdits[box[@"start"]]=MZUpdatedReferences(data,box,@"forc",track.forcedCompanionTrackID);
        NSString *tag=track.extendedLanguage ?: @"";
        if(![tag isEqual:info[@"extendedLanguage"]]) tagEdits[box[@"start"]]=tag;
    }
    for(MZSubtitleAudioTrack *audio in _audioTracks) {
        NSDictionary *info=_trackInfo[@(audio.trackID)], *box=info[@"box"];
        if(audio.followsTrackID!=[[info[@"references"] firstObject] unsignedIntValue])
            referenceEdits[box[@"start"]]=MZUpdatedReferences(data,box,@"folw",audio.followsTrackID);
    }
    if(!referenceEdits.count && !tagEdits.count) return data;
    NSDictionary *root=[MZBoxes(data,NSMakeRange(0,data.length)) firstObject];
    NSMutableArray *rootParts=[NSMutableArray array];
    for(NSDictionary *box in MZBoxes(data,MZPayload(root))) {
        NSData *references=referenceEdits[box[@"start"]];
        NSString *extendedLanguage=tagEdits[box[@"start"]];
        if(!references && !extendedLanguage) { [rootParts addObject:MZBoxData(data,box)]; continue; }
        NSMutableArray *trackParts=[NSMutableArray array];
        BOOL wroteReferences=NO;
        for(NSDictionary *child in MZBoxes(data,MZPayload(box))) {
            if(references && [child[@"type"] isEqual:@"tref"]) {
                if(!wroteReferences && references.length) [trackParts addObject:references];
                wroteReferences=YES;
            } else if(extendedLanguage && [child[@"type"] isEqual:@"mdia"]) {
                NSMutableArray *mediaParts=[NSMutableArray array];
                for(NSDictionary *mediaChild in MZBoxes(data,MZPayload(child)))
                    if(![mediaChild[@"type"] isEqual:@"elng"]) [mediaParts addObject:MZBoxData(data,mediaChild)];
                if(extendedLanguage.length) {
                    NSMutableData *tag=[NSMutableData dataWithLength:4];
                    [tag appendData:[extendedLanguage dataUsingEncoding:NSUTF8StringEncoding]];
                    uint8_t zero=0; [tag appendBytes:&zero length:1]; [mediaParts addObject:MZAtom(@"elng",tag)];
                }
                [trackParts addObject:MZRebox(data,child,mediaParts)];
            } else [trackParts addObject:MZBoxData(data,child)];
        }
        if(!wroteReferences && references.length) [trackParts addObject:references];
        [rootParts addObject:MZRebox(data,box,trackParts)];
    }
    NSData *result=MZRebox(data,root,rootParts);
    if(result.length>64*1024*1024) @throw [NSException exceptionWithName:@"MP4" reason:@"Updated movie metadata exceeds the 64 MiB limit." userInfo:nil];
    return result;
}

- (NSDictionary *)pendingEdits {
    NSMutableDictionary *subtitles=[NSMutableDictionary dictionary], *audio=[NSMutableDictionary dictionary];
    for(MZSubtitleTrack *track in _tracks) {
        if(!track.editable) continue;
        NSDictionary *info=_trackInfo[@(track.trackID)], *header=info[@"header"];
        NSMutableDictionary *fields=[NSMutableDictionary dictionary];
        if(track.forcedModeEdited) {
            uint32_t bits=MZForcedDisplayFlags(track.forcedMode);
            for(NSNumber *offset in track.flagOffsets)
                if((MZRead32(_movie,offset.unsignedIntegerValue)&0xC0000000)!=bits) { fields[@"mode"]=@(track.forcedMode); break; }
        }
        NSArray *ids=info[@"references"];
        if(track.forcedCompanionTrackID!=[ids.firstObject unsignedIntValue] || track.companionReferenceCount!=ids.count)
            fields[@"companion"]=@(track.forcedCompanionTrackID);
        if(![track.language isEqual:info[@"language"]]) fields[@"language"]=track.language;
        NSString *tag=track.extendedLanguage ?: @"";
        if(![tag isEqual:info[@"extendedLanguage"]]) fields[@"tag"]=tag;
        if(track.enabled!=[header[@"enabled"] boolValue]) fields[@"enabled"]=@(track.enabled);
        if(track.alternateGroup!=[header[@"group"] shortValue]) fields[@"group"]=@(track.alternateGroup);
        if(fields.count) subtitles[@(track.trackID)]=fields;
    }
    for(MZSubtitleAudioTrack *track in _audioTracks) {
        NSArray *ids=_trackInfo[@(track.trackID)][@"references"];
        if(track.followsTrackID!=[ids.firstObject unsignedIntValue]) audio[@(track.trackID)]=@(track.followsTrackID);
    }
    if(!subtitles.count && !audio.count) return nil;
    return @{@"subtitles":subtitles,@"audio":audio,@"size":_attributes[NSFileSize],@"date":_attributes[NSFileModificationDate]};
}

+ (BOOL)sourceURL:(NSURL *)url matchesPendingEdits:(NSDictionary *)edits error:(NSError **)error {
    NSDictionary *attrs=[[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:error];
    if(!attrs) return NO;
    if([attrs[NSFileSize] isEqual:edits[@"size"]] && [attrs[NSFileModificationDate] isEqual:edits[@"date"]]) return YES;
    if(error) *error=MZSubtitleError(@"The source file changed after the subtitle settings were edited. Reload the file and reapply the settings.");
    return NO;
}

- (BOOL)applyPendingEdits:(NSDictionary *)edits error:(NSError **)error {
    for(NSNumber *identifier in edits[@"subtitles"]) {
        MZSubtitleTrack *track=[self trackWithID:identifier.unsignedIntValue];
        if(!track.editable) return [self fail:@"An edited timed-text track is missing from the output." error:error];
        NSDictionary *fields=edits[@"subtitles"][identifier];
        if(fields[@"mode"]) track.forcedMode=[fields[@"mode"] integerValue];
        if(fields[@"companion"]) track.forcedCompanionTrackID=[fields[@"companion"] unsignedIntValue];
        if(fields[@"language"]) track.language=fields[@"language"];
        if(fields[@"tag"]) track.extendedLanguage=fields[@"tag"];
        if(fields[@"enabled"]) track.enabled=[fields[@"enabled"] boolValue];
        if(fields[@"group"]) track.alternateGroup=[fields[@"group"] shortValue];
    }
    for(NSNumber *identifier in edits[@"audio"]) {
        MZSubtitleAudioTrack *sound=nil;
        for(MZSubtitleAudioTrack *candidate in _audioTracks)
            if(candidate.trackID==identifier.unsignedIntValue) { sound=candidate; break; }
        if(!sound) return [self fail:@"An edited audio track is missing from the output." error:error];
        sound.followsTrackID=[edits[@"audio"][identifier] unsignedIntValue];
    }
    return YES;
}

- (MZSubtitleFile *)snapshotWithEdits:(NSError **)error {
    MZSubtitleFile *snapshot=[[MZSubtitleFile alloc] initWithURL:_url error:error];
    if(!snapshot) return nil;
    if(_movieOffset!=snapshot->_movieOffset || ![_movie isEqual:snapshot->_movie] ||
       ![_attributes[NSFileSize] isEqual:snapshot->_attributes[NSFileSize]] ||
       ![_attributes[NSFileModificationDate] isEqual:snapshot->_attributes[NSFileModificationDate]]) {
        [self fail:@"The source changed. Reload it before saving subtitle settings." error:error]; return nil;
    }
    for(MZSubtitleTrack *before in _tracks) if(before.editable) {
        MZSubtitleTrack *after=[snapshot trackWithID:before.trackID];
        if(before.forcedModeEdited) after.forcedMode=before.forcedMode;
        after.forcedCompanionTrackID=before.forcedCompanionTrackID;
        after.companionReferenceCount=before.companionReferenceCount; after.language=before.language;
        after.extendedLanguage=before.extendedLanguage; after.alternateGroup=before.alternateGroup; after.enabled=before.enabled;
    }
    for(NSUInteger i=0;i<_audioTracks.count;i++)
        snapshot.audioTracks[i].followsTrackID=self.audioTracks[i].followsTrackID;
    return snapshot;
}

- (BOOL)saveCopyToURL:(NSURL *)destination error:(NSError **)error {
    if(!self.editableTrackCount) {
        if(error) *error=MZSubtitleError(@"This file has no editable timed-text subtitle tracks.");
        return NO;
    }
    if(![self validatePairings:error]) return NO;
    NSFileManager *manager=[NSFileManager defaultManager];
    if([manager fileExistsAtPath:destination.path]) {
        if(error) *error=MZSubtitleError(@"Choose a new output filename. Existing files and the original are never overwritten.");
        return NO;
    }
    NSURL *temp=[[destination URLByDeletingLastPathComponent] URLByAppendingPathComponent:
        [NSString stringWithFormat:@".metaz-subtitles-%@.tmp",[[NSUUID UUID] UUIDString]]];
    BOOL success=NO;
    @try {
        NSData *movie=[self updatedMovie];
        if(movie.length!=_movie.length && _openEndedOffset && _openEndedSize>UINT32_MAX)
            return [self fail:@"This file ends with a media atom larger than 4 GiB with no explicit size. Remux it before adding or removing companion links." error:error];
        NSDictionary *now=[manager attributesOfItemAtPath:_url.path error:error];
        if(!now) return NO;
        if(![now[NSFileSize] isEqual:_attributes[NSFileSize]] || ![now[NSFileModificationDate] isEqual:_attributes[NSFileModificationDate]]) {
            if(error) *error=MZSubtitleError(@"The source file changed. Reload it before saving subtitles."); return NO;
        }
        if(![manager copyItemAtURL:_url toURL:temp error:error]) return NO;
        NSFileHandle *file=[NSFileHandle fileHandleForUpdatingURL:temp error:error];
        if(!file) return NO;
        @try {
            [file seekToFileOffset:_movieOffset];
            if(![[file readDataOfLength:_movie.length] isEqual:_movie]) {
                if(error) *error=MZSubtitleError(@"The source movie metadata changed. Reload it before saving."); return NO;
            }
            if(movie.length==_movie.length) {
                [file seekToFileOffset:_movieOffset]; [file writeData:movie];
            } else {
                // Retire the old moov and append the new one: stco/co64/media offsets stay valid.
                if(_openEndedOffset) {
                    uint32_t size=CFSwapInt32HostToBig((uint32_t)_openEndedSize);
                    [file seekToFileOffset:_openEndedOffset.unsignedLongLongValue];
                    [file writeData:[NSData dataWithBytes:&size length:4]];
                }
                [file seekToEndOfFile]; [file writeData:movie];
                NSMutableData *freeHeader=[NSMutableData dataWithLength:8];
                MZWrite32(freeHeader,0,(uint32_t)_movie.length);
                [freeHeader replaceBytesInRange:NSMakeRange(4,4) withBytes:"free"];
                [file seekToFileOffset:_movieOffset]; [file writeData:freeHeader];
            }
            [file synchronizeFile];
        } @finally { [file closeFile]; }
        MZSubtitleFile *verified=[[MZSubtitleFile alloc] initWithURL:temp error:error];
        if(!verified || ![verified validatePairings:error]) return NO;
        for(MZSubtitleTrack *track in _tracks) if(track.editable) {
            MZSubtitleTrack *saved=[verified trackWithID:track.trackID];
            if(!saved || saved.forcedMode!=track.forcedMode || saved.forcedCompanionTrackID!=track.forcedCompanionTrackID ||
               saved.alternateGroup!=track.alternateGroup || saved.enabled!=track.enabled ||
               ![saved.language isEqual:track.language] || ![(saved.extendedLanguage ?: @"") isEqual:(track.extendedLanguage ?: @"")])
                return [self fail:@"The saved subtitle settings could not be verified. No output file was published." error:error];
        }
        if(verified.audioTracks.count!=self.audioTracks.count)
            return [self fail:@"The saved audio track list could not be verified." error:error];
        for(NSUInteger i=0;i<_audioTracks.count;i++) {
            MZSubtitleAudioTrack *saved=verified.audioTracks[i], *expected=self.audioTracks[i];
            if(saved.trackID!=expected.trackID || saved.followsTrackID!=expected.followsTrackID)
                return [self fail:@"The saved audio track’s default subtitle could not be verified." error:error];
        }
        success=[manager moveItemAtURL:temp toURL:destination error:error];
    } @catch(NSException *exception) { if(error) *error=MZSubtitleError(exception.reason); }
      @finally { if(!success) [manager removeItemAtURL:temp error:NULL]; }
    return success;
}
@end
