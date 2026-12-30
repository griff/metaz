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
        progressOutput = [[NSMutableString alloc] init];
    }
    return self;
}

- (void)setupStandardOutput
{
    [self setStandardOutput:[NSPipe pipe]];
    NSFileHandle *handle=[[self standardOutput] fileHandleForReading];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(standardOutputGotData:)
                                               name:NSFileHandleReadCompletionNotification object:handle];
    [handle readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
}

- (void)consumeProgressData:(NSData *)data
{
    // Pipe reads may split a percentage, or contain many CR-delimited updates.
    NSString *text=[[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    if(text) [progressOutput appendString:text];
    NSCharacterSet *ends=[NSCharacterSet characterSetWithCharactersInString:@"\r\n"];
    NSRange end;
    while((end=[progressOutput rangeOfCharacterFromSet:ends]).location!=NSNotFound) {
        NSString *line=[progressOutput substringToIndex:end.location];
        [progressOutput deleteCharactersInRange:NSMakeRange(0,end.location+1)];
        static NSRegularExpression *pattern=nil;
        if(!pattern) pattern=[[NSRegularExpression alloc] initWithPattern:@"^\\s*Progress:[^\\r\\n]*?([0-9]+)%" options:0 error:NULL];
        NSTextCheckingResult *match=[pattern firstMatchInString:line options:0 range:NSMakeRange(0,line.length)];
        if(match) {
            int percent=[[line substringWithRange:[match rangeAtIndex:1]] intValue];
            if(percent>=0 && percent<=100 && MIN(percent,99)>lastPercent) {
                // Chapter validation and publishing still follow the helper's write.
                lastPercent=MIN(percent,99);
                [controller notifyPercent:lastPercent];
            }
        }
    }
    // Bound retained diagnostic text even if a helper emits an unterminated line.
    if(progressOutput.length>8192) [progressOutput deleteCharactersInRange:NSMakeRange(0,progressOutput.length-8192)];
}

- (void)taskTerminatedWithStatus:(int)status
{
    [self consumeProgressData:[@"\n" dataUsingEncoding:NSASCIIStringEncoding]];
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

- (void)standardOutputGotData:(NSNotification *)note
{
    if(self.finished)
        return;
    NSData* data = [[note userInfo]
            objectForKey:NSFileHandleNotificationDataItem];
    [self consumeProgressData:data];
        
    if([task isRunning])
    {
        [[[task standardOutput] fileHandleForReading]
            readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
    }
}

@end
