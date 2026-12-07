//
//  NSObject-ProtectedKeyValue.m
//  MetaZ
//
//  Created by Brian Olsen on 16/10/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "NSObject+ProtectedKeyValue.h"


@implementation NSObject (ProtectedKeyValue)

- (id)protectedValueForKey:(NSString *)key
{
    @try {
        return [self valueForKey:key];
    }
    @catch (NSException * e) {
        if(![[e name] isEqual:@"NSUnknownKeyException"])
            @throw;
    }
    return NSNotApplicableMarker;
}

- (id)protectedValueForKeyPath:(NSString *)keyPath
{
    @try {
        // Foundation's valueForKeyPath: leaks the key path components it has
        // split off when a lookup throws NSUnknownKeyException, which is how
        // this method is expected to be used. Walk plain key paths with
        // valueForKey: instead. Paths with collection operators keep using
        // valueForKeyPath:.
        if([keyPath rangeOfString:@"@"].location != NSNotFound)
            return [self valueForKeyPath:keyPath];
        id value = self;
        for(NSString* key in [keyPath componentsSeparatedByString:@"."])
        {
            if(value == nil)
                return nil;
            value = [value valueForKey:key];
        }
        return value;
    }
    @catch (NSException * e) {
        if(![[e name] isEqual:@"NSUnknownKeyException"])
            @throw;
    }
    return NSNotApplicableMarker;
}

@end
