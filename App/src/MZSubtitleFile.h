#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, MZSubtitleForcedMode) {
    MZSubtitleForcedNone,
    MZSubtitleForcedSome,
    MZSubtitleForcedAll,
    MZSubtitleForcedMixed // Existing sample descriptions disagree.
};

@interface MZSubtitleAudioTrack : NSObject
@property(nonatomic) uint32_t trackID;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSString *language;
@property(nonatomic) uint32_t followsTrackID;
@end

@interface MZSubtitleTrack : NSObject
@property(nonatomic) uint32_t trackID;
@property(nonatomic, copy) NSString *language;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSString *format;
@property(nonatomic, copy) NSString *unsupportedReason;
@property(nonatomic, readonly) BOOL editable;
@property(nonatomic) BOOL forced;
@property(nonatomic) MZSubtitleForcedMode forcedMode;
@property(nonatomic, readonly) BOOL hasForcedSamples; // Some-samples-forced bit in the source file.
@property(nonatomic) uint32_t forcedCompanionTrackID;
@property(nonatomic) NSUInteger companionReferenceCount;
@property(nonatomic) int16_t alternateGroup;
@property(nonatomic) BOOL enabled;
@property(nonatomic, copy) NSString *extendedLanguage;
@property(nonatomic, strong) NSArray *flagOffsets;
@end

// Edits tx3g flags and subtitle pairing metadata. Media samples/offsets never move.
@interface MZSubtitleFile : NSObject
@property(nonatomic, readonly, strong) NSURL *url;
@property(nonatomic, readonly, strong) NSArray *tracks;
@property(nonatomic, readonly, strong) NSArray<MZSubtitleAudioTrack *> *audioTracks;
@property(nonatomic, readonly) NSUInteger editableTrackCount;
- (id)initWithURL:(NSURL *)url error:(NSError **)error;
- (MZSubtitleTrack *)trackWithID:(uint32_t)trackID;
- (BOOL)validatePairings:(NSError **)error;
// Explicit repair: match the companion's language/group and set regular/forced roles.
- (BOOL)matchCompanionSettingsForTrack:(MZSubtitleTrack *)track error:(NSError **)error;
// Queue archives contain track IDs and edited settings, never file offsets.
- (NSDictionary *)pendingEdits;
- (BOOL)applyPendingEdits:(NSDictionary *)edits error:(NSError **)error;
+ (BOOL)sourceURL:(NSURL *)url matchesPendingEdits:(NSDictionary *)edits error:(NSError **)error;
- (MZSubtitleFile *)snapshotWithEdits:(NSError **)error;
- (BOOL)saveCopyToURL:(NSURL *)destination error:(NSError **)error;
@end
