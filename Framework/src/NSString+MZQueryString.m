//
//  NSString+MZQueryString.m
//  MetaZ
//
//  Created by Brian Olsen on 16/12/11.
//  Copyright 2011 Maven-Group. All rights reserved.
//

#import "NSString+MZQueryString.h"


@implementation NSString (MZQueryString)

+ (NSString *)mz_queryStringForParameterDictionary:(NSDictionary *)theParameters;
{
    // RFC 3986 unreserved characters: ALPHA / DIGIT / "-" / "." / "_" / "~"
    // All reserved and other characters are percent-encoded for safe query parameter encoding.
    NSMutableCharacterSet *allowed = [[NSCharacterSet alphanumericCharacterSet] mutableCopy];
    [allowed addCharactersInString:@"-._~"];

    NSMutableDictionary* temp = [NSMutableDictionary dictionary];
    for(NSString* key in theParameters)
    {
        NSString *encodedKey = [key stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        NSString *encodedValue = [[theParameters objectForKey:key] stringByAddingPercentEncodingWithAllowedCharacters:allowed];
        if(encodedKey && encodedValue)
            [temp setObject:encodedValue forKey:encodedKey];
    }
    NSArray* paramNames = [[temp allKeys] sortedArrayUsingSelector:@selector(compare:)];
	NSMutableString *queryString = [NSMutableString string];
	int i, n = [paramNames count];
	for (i = 0; i < n; i++) {
		NSString *paramName = [paramNames objectAtIndex:i];
		[queryString appendFormat:@"%@=%@", paramName, [temp objectForKey:paramName]];
		if (i < n - 1) [queryString appendString:@"&"];
	}
	return queryString;
}

@end
