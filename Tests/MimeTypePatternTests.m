//
//  MimeTypePatternTests.m
//  MetaZTests
//

#import <XCTest/XCTest.h>
#import <MetaZKit/MetaZKit.h>

@interface MimeTypePatternTests : XCTestCase
@end

@implementation MimeTypePatternTests

- (void)testMatchingPatterns
{
    XCTAssertTrue([@"testtype/mcTest" matchesMimeTypePattern:@"*"]);
    XCTAssertTrue([@"testtype/mcTest" matchesMimeTypePattern:@"testtype/*"]);
    XCTAssertTrue([@"testtype/mcTest" matchesMimeTypePattern:@"testtype/mcTest"]);
}

- (void)testCaseIsIgnored
{
    XCTAssertTrue([@"testtype/mcTest" matchesMimeTypePattern:@"TESTTYPE/*"]);
    XCTAssertTrue([@"testtype/mcTest" matchesMimeTypePattern:@"TESTTYPE/mctest"]);
}

- (void)testOtherTypesDoNotMatch
{
    XCTAssertFalse([@"testtype/mcTest" matchesMimeTypePattern:@"testtyp/*"]);
    XCTAssertFalse([@"testtype/mcTest" matchesMimeTypePattern:@"testtype/mTest"]);
}

@end
