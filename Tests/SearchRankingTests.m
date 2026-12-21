#import <Cocoa/Cocoa.h>
#import "MZMetaSearcher.h"

static void check(BOOL condition, NSString *message) {
    if(!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}
static MZSearchResult *result(NSString *show, NSString *title, int episode) {
    return [MZSearchResult resultWithOwner:nil dictionary:@{MZTVShowTagIdent:show, MZTitleTagIdent:title,
        MZTVSeasonTagIdent:@1, MZTVEpisodeTagIdent:@(episode)}];
}
int main(void) { @autoreleasepool {
    NSDictionary *terms=@{MZTVShowTagIdent:@"Timeless",MZTitleTagIdent:@"The Alamo",MZTVSeasonTagIdent:@1};
    MZSearchResult *sports=result(@"Timeless",@"World Pond Hockey Championships",5);
    MZSearchResult *pilot=result(@"Timeless (2016)",@"Pilot",1);
    MZSearchResult *alamo=result(@"Timeless (2016)",@"The Alamo",5);
    MZSearchResult *other=result(@"Another Show",@"The Alamo",5);
    NSArray *original=@[sports,pilot,other,alamo];
    NSArray *sorted=[original sortedArrayUsingComparator:^NSComparisonResult(id a,id b) {
        return [MZMetaSearcher compareResult:a toResult:b searchTerms:terms];
    }];
    check(sorted[0]==alamo,@"matching episode of year-qualified show precedes identically named sports series");
    check(sorted.count==original.count,@"whole-season and alternative results remain available");
    NSDictionary *season=@{MZTVShowTagIdent:@"TIMELESS",MZTVSeasonTagIdent:@1};
    check([MZMetaSearcher compareResult:pilot toResult:alamo searchTerms:season]==NSOrderedAscending,@"season results retain episode order without an episode query");
    NSDictionary *specific=@{MZTVShowTagIdent:@"Timeless",MZTitleTagIdent:@"Pilot",MZTVSeasonTagIdent:@1,MZTVEpisodeTagIdent:@5};
    check([MZMetaSearcher compareResult:alamo toResult:pilot searchTerms:specific]==NSOrderedAscending,@"explicit episode number takes precedence over stale title");
    check([MZMetaSearcher compareResult:[NSObject new] toResult:alamo searchTerms:terms]==NSOrderedAscending,@"file metadata row stays available at the top");
    puts("Search ranking tests passed (same-name series, episode title, explicit numbers, whole-season results).");
} return 0; }
