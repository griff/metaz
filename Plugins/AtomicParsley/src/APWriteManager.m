//
//  APWriteManager.m
//  MetaZ
//
//  Created by Brian Olsen on 29/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "APWriteManager.h"


@implementation APSubtitleWriteTask {
    NSURL *_sourceURL, *_metadataURL, *_outputURL;
    NSDictionary *_settings;
    BOOL _expectsOutput;
}
- (instancetype)initWithEdits:(MetaEdits *)edits metadataURL:(NSURL *)metadataURL expectsMetadataOutput:(BOOL)expectsOutput {
    if((self=[super init])) {
        _sourceURL=[NSURL fileURLWithPath:edits.loadedFileName];
        _outputURL=[NSURL fileURLWithPath:edits.savedTempFileName];
        _metadataURL=[metadataURL copy];
        _settings=[edits.subtitleEdits copy];
        _expectsOutput=expectsOutput;
    }
    return self;
}
- (void)main {
    @autoreleasepool {
        NSError *error=nil;
        if(_settings[@"inputError"]) {
            self.error=[NSError errorWithDomain:@"MetaZ.Subtitles" code:1 userInfo:@{NSLocalizedDescriptionKey:_settings[@"inputError"]}];
            return;
        }
        if(![MZSubtitleFile sourceURL:_sourceURL matchesPendingEdits:_settings error:&error]) {
            self.error=error;
            return;
        }
        // An earlier write that couldn't be moved into place leaves its output behind.
        // The original is still here, so it can be made again.
        [[NSFileManager defaultManager] removeItemAtURL:_outputURL error:NULL];
        // AtomicParsley can legitimately produce no file when no tags changed.
        BOOL hasMetadataOutput=[[NSFileManager defaultManager] fileExistsAtPath:_metadataURL.path];
        NSURL *input=(_expectsOutput || hasMetadataOutput) ? _metadataURL : _sourceURL;
        MZSubtitleFile *file=[[MZSubtitleFile alloc] initWithURL:input error:&error];
        if(!file || ![file applyPendingEdits:_settings error:&error] || ![file saveCopyToURL:_outputURL error:&error])
            self.error=error;
    }
}
@end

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
    if(_intermediateMetadataURL) [[NSFileManager defaultManager] removeItemAtURL:_intermediateMetadataURL error:NULL];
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

- (void)standardOutputGotData:(NSNotification *)note
{
    if(self.finished)
        return;
    NSData* data = [[note userInfo]
            objectForKey:NSFileHandleNotificationDataItem];
    NSString* str = [[NSString alloc]
            initWithData:data
                encoding:NSUTF8StringEncoding];
    NSString* origStr = str;
    str = [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if([str hasPrefix:@"Started writing to temp file."])
        str = [str substringFromIndex:29];
    str = [str stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    int percent = [str intValue];
    MZLoggerDebug(@"Got data: %d '%@'", percent, origStr);
    if(percent > 0)
        [controller notifyPercent:percent];
        
    if([task isRunning])
    {
        [[[task standardOutput] fileHandleForReading]
            readInBackgroundAndNotify];
    }
}

@end
