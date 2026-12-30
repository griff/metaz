//
//  APWriteManager.m
//  MetaZ
//
//  Created by Brian Olsen on 29/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "APWriteManager.h"


@implementation APChapterWriteTask

+ (id)taskWithFileName:(NSString *)fileName chaptersFile:(NSString *)chaptersFile
{
    return [[self alloc] initWithFileName:fileName chaptersFile:chaptersFile];
}

- (id)initWithFileName:(NSString *)fileName chaptersFile:(NSString *)theChaptersFile
{
    self = [super init];
    if(self)
    {
        chaptersFile = theChaptersFile;
        if([chaptersFile length] == 0)
            [self setArguments:[NSArray arrayWithObjects:@"-r", fileName, nil]];
        else
            [self setArguments:[NSArray arrayWithObjects:@"--import", chaptersFile, fileName, nil]];

    }
    return self;
}

- (void)taskTerminatedWithStatus:(int)status
{
    NSError* tempError = nil;
    NSFileManager* mgr = [NSFileManager manager];
    if([chaptersFile length]>0)
    {
        if(![mgr removeItemAtPath:chaptersFile error:&tempError])
        {
            MZLoggerError(@"Failed to remove temp chapters file %@", [tempError localizedDescription]);
            tempError = nil;
        }
    }
    
    [self setErrorFromStatus:status];
    self.executing = NO;
    self.finished = YES;
}

@end


@implementation APWriteOperationsController

+ (id)controllerWithProvider:(AtomicParsleyPlugin *)provider
                    delegate:(id<MZDataWriteDelegate>)delegate
                       edits:(MetaEdits *)edits
{
    return [[self alloc] initWithProvider:provider delegate:delegate edits:edits];
}

- (id)initWithProvider:(AtomicParsleyPlugin *)theProvider
              delegate:(id<MZDataWriteDelegate>)theDelegate
                 edits:(MetaEdits *)theEdits
{
    self = [super init];
    if(self)
    {
        provider = theProvider;
        delegate = theDelegate;
        edits = theEdits;
    }
    return self;
}

- (void)operationsFinished
{
    if(self.error || self.cancelled)
    {
        if([delegate respondsToSelector:@selector(dataProvider:controller:writeCanceledForEdits:error:)])
            [delegate dataProvider:provider controller:self writeCanceledForEdits:edits error:error];
    }
    else
    {
        if([delegate respondsToSelector:@selector(dataProvider:controller:writeFinishedForEdits:)])
            [delegate dataProvider:provider controller:self writeFinishedForEdits:edits];
    }

    [provider removeWriteManager:self];
}

- (void)notifyPercent:(int)percent
{
    if([delegate respondsToSelector:@selector(dataProvider:controller:writeFinishedForEdits:percent:)])
        [delegate dataProvider:provider controller:self writeFinishedForEdits:edits percent:percent];
}

@end


@implementation APMainWriteTask

+ (id)taskWithController:(APWriteOperationsController*)controller
             pictureFile:(NSString *)file
{
    return [[self alloc] initWithController:controller pictureFile:file];
}

- (id)initWithController:(APWriteOperationsController*)theController
             pictureFile:(NSString *)file;
{
    self = [super init];
    if(self)
    {
        controller = theController;
        pictureFile = file;
        unreadOutput = [[NSMutableString alloc] init];
    }
    return self;
}

- (void)taskTerminatedWithStatus:(int)status
{
    NSError* tempError = nil;
    NSFileManager* mgr = [NSFileManager manager];

    if(pictureFile)
    {
        if(![mgr removeItemAtPath:pictureFile error:&tempError])
        {
            MZLoggerError(@"Failed to remove temp picture file %@", [tempError localizedDescription]);
            tempError = nil;
        }
    }
    
    [self setErrorFromStatus:status];
    self.executing = NO;
    self.finished = YES;
}

// AtomicParsley ends each progress line with a carriage return:
//  Progress: ==============> 26% ---------------------|
// One read can hold part of a line or several lines.
- (void)readProgress:(NSData *)data
{
    NSString* str = [[NSString alloc]
            initWithData:data
                encoding:NSISOLatin1StringEncoding];
    [unreadOutput appendString:str];

    NSArray* lines = [unreadOutput componentsSeparatedByCharactersInSet:
        [NSCharacterSet newlineCharacterSet]];
    [unreadOutput setString:[lines lastObject]];

    int percent = 0;
    for(NSString* line in [lines subarrayWithRange:NSMakeRange(0, [lines count]-1)])
    {
        NSScanner* scanner = [NSScanner scannerWithString:line];
        int value = 0;
        if([scanner scanString:@"Progress:" intoString:NULL] &&
            [scanner scanUpToCharactersFromSet:[NSCharacterSet decimalDigitCharacterSet] intoString:NULL] &&
            [scanner scanInt:&value] &&
            [scanner scanString:@"%" intoString:NULL])
        {
            percent = value;
        }
    }
    MZLoggerDebug(@"Got data: %d '%@'", percent, str);
    if(percent > 0)
        [controller notifyPercent:percent];
}

- (void)standardOutputGotData:(NSNotification *)note
{
    if(self.finished)
        return;
    NSData* data = [[note userInfo]
            objectForKey:NSFileHandleNotificationDataItem];
    [self readProgress:data];
        
    if([task isRunning])
    {
        [[[task standardOutput] fileHandleForReading]
            readInBackgroundAndNotify];
    }
}

@end
