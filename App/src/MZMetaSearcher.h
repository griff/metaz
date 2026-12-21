//
//  MZMetaSearch.h
//  MetaZ
//
//  Created by Brian Olsen on 04/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <MetaZKit/MetaZKit.h>

@interface MZMetaSearcher : NSObject <MZSearchProviderDelegate> {
    NSMutableArray* results;
    BOOL hasFake;
    NSDictionary* searchTerms;
    NSMapTable* resultRanks;
}
@property(readonly) NSArray* results;
@property(strong) id fakeResult;

+ (MZMetaSearcher *)sharedSearcher;

- (void)startSearchWithData:(NSDictionary *)data;
- (void)clearResults;
- (NSComparisonResult)compareResult:(id)first toResult:(id)second;
+ (NSComparisonResult)compareResult:(id)first toResult:(id)second searchTerms:(NSDictionary *)terms;

@end
