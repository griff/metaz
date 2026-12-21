//
//  MZMetaSearch.m
//  MetaZ
//
//  Created by Brian Olsen on 04/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "MZMetaSearcher.h"

static NSString *MZMatchText(id value) {
    if(![value isKindOfClass:NSString.class]) return @"";
    value=[value stringByReplacingOccurrencesOfString:@"\\s*\\([12][0-9]{3}\\)\\s*$" withString:@"" options:NSRegularExpressionSearch range:NSMakeRange(0,[value length])];
    NSString *folded=[value stringByFoldingWithOptions:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch locale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
    NSArray *words=[folded componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]];
    return [[words filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
}
static NSInteger MZTextMatch(id candidate, id query) {
    NSString *a=MZMatchText(candidate), *b=MZMatchText(query);
    if(!a.length || !b.length) return 0;
    if([a isEqual:b]) return 100;
    if([a containsString:b]) return 50;
    NSSet *words=[NSSet setWithArray:[a componentsSeparatedByString:@" "]];
    NSArray *wanted=[b componentsSeparatedByString:@" "];
    NSUInteger matches=0;
    for(NSString *word in wanted) if([words containsObject:word]) matches++;
    return 25*matches/wanted.count;
}
static NSInteger MZResultMatch(MZSearchResult *result, NSDictionary *terms) {
    NSDictionary *values=result.values;
    NSInteger score=MZTextMatch(values[MZTVShowTagIdent],terms[MZTVShowTagIdent])*10000;
    for(NSString *key in @[MZTVSeasonTagIdent,MZTVEpisodeTagIdent]) {
        NSNumber *wanted=terms[key], *actual=values[key];
        if([wanted isKindOfClass:NSNumber.class] && [actual isKindOfClass:NSNumber.class] && [wanted isEqualToNumber:actual])
            score += [key isEqual:MZTVSeasonTagIdent] ? 10000 : 1000;
    }
    score += MZTextMatch(values[MZTitleTagIdent],terms[MZTitleTagIdent])*5;
    id wantedDate=terms[MZDateTagIdent], actualDate=values[MZDateTagIdent];
    if([wantedDate isKindOfClass:NSDate.class] && [actualDate isKindOfClass:NSDate.class]) {
        NSCalendar *calendar=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        if([calendar component:NSCalendarUnitYear fromDate:wantedDate]==[calendar component:NSCalendarUnitYear fromDate:actualDate]) score+=100;
    }
    return score;
}
static NSString *MZResultOrderKey(MZSearchResult *result) {
    NSDictionary *values=result.values;
    NSString *show=MZMatchText(values[MZTVShowTagIdent]), *title=MZMatchText(values[MZTitleTagIdent]);
    NSInteger season=[values[MZTVSeasonTagIdent] respondsToSelector:@selector(integerValue)] ? [values[MZTVSeasonTagIdent] integerValue] : 0;
    NSInteger episode=[values[MZTVEpisodeTagIdent] respondsToSelector:@selector(integerValue)] ? [values[MZTVEpisodeTagIdent] integerValue] : 0;
    return [NSString stringWithFormat:@"%@ %010ld %010ld %@",show,(long)season,(long)episode,title];
}

@implementation MZMetaSearcher

#pragma mark - initialization 

static MZMetaSearcher* sharedSearcher = nil;

+(MZMetaSearcher *)sharedSearcher {
    if(!sharedSearcher)
        [[MZMetaSearcher alloc] init];
    return sharedSearcher;
}

-(id)init {
    self = [super init];

    if(sharedSearcher)
    {
        self = sharedSearcher;
    } else if(self)
    {
        results = [[NSMutableArray alloc] init];
        resultRanks = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsStrongMemory|NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory capacity:0];
        //[results addObject:[MZSearchResult result]];
        sharedSearcher = self;
    }
    return self;
}

#pragma mark - properties
@synthesize results;

- (id)fakeResult
{
    if(hasFake)
        return [results objectAtIndex:0];
    return nil;
}

- (void)setFakeResult:(id)result
{
    [self willChangeValueForKey:@"results"];
    if(!result)
    {
        if(hasFake)
            [results removeObjectAtIndex:0];
        hasFake = NO;
    }
    else if(hasFake)
    {
        [results replaceObjectAtIndex:0 withObject:result];
    }
    else
    {
        [results insertObject:result atIndex:0];
        hasFake = YES;
    }
    [self didChangeValueForKey:@"results"];
}

#pragma mark - Actions

- (void)startSearchWithData:(NSDictionary *)data;
{
     searchTerms=[data copy];
    [self clearResults];
    [[MZPluginController sharedInstance] searchAllWithData:data delegate:self];
}

- (void)clearResults
{
    [resultRanks removeAllObjects];
    NSInteger expected = hasFake ? 1 : 0;
    if([results count] > expected)
    {
        [self willChangeValueForKey:@"results"];
        if(!hasFake)
            [results removeAllObjects];
        else
            [results removeObjectsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, [results count]-1)]];
        [self didChangeValueForKey:@"results"];
    }
}


#pragma mark - MZSearchProviderDelegate implementation

- (void) searchProvider:(MZSearchProviderPlugin *)provider result:(NSArray*)result
{
    if(!result.count) return;
    [self willChangeValueForKey:@"results"];
    [results addObjectsFromArray:result];
    [results sortUsingComparator:^NSComparisonResult(id first, id second) {
        return [self compareResult:first toResult:second];
    }];
    [self didChangeValueForKey:@"results"];
}

- (NSComparisonResult)compareResult:(id)first toResult:(id)second {
    if(![first isKindOfClass:MZSearchResult.class] || ![second isKindOfClass:MZSearchResult.class])
        return [MZMetaSearcher compareResult:first toResult:second searchTerms:searchTerms];
    // Tokenize and score each result once, keeping streaming searches responsive.
    for(MZSearchResult *result in @[first,second]) {
        if(![resultRanks objectForKey:result])
            [resultRanks setObject:@[@(MZResultMatch(result,searchTerms)),MZResultOrderKey(result)] forKey:result];
    }
    NSArray *a=[resultRanks objectForKey:first], *b=[resultRanks objectForKey:second];
    NSComparisonResult order=[b[0] compare:a[0]];
    return order==NSOrderedSame ? [a[1] localizedStandardCompare:b[1]] : order;
}

+ (NSComparisonResult)compareResult:(id)first toResult:(id)second searchTerms:(NSDictionary *)terms {
    BOOL a=[first isKindOfClass:MZSearchResult.class], b=[second isKindOfClass:MZSearchResult.class];
    if(!a || !b) return a==b ? NSOrderedSame : (a ? NSOrderedDescending : NSOrderedAscending);
    NSInteger firstScore=MZResultMatch(first,terms), secondScore=MZResultMatch(second,terms);
    if(firstScore!=secondScore) return firstScore>secondScore ? NSOrderedAscending : NSOrderedDescending;
    return [MZResultOrderKey(first) localizedStandardCompare:MZResultOrderKey(second)];
}

@end
