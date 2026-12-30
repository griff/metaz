//
//  main.m
//  MetaZ
//
//  Created by Brian Olsen on 20/08/09.
//  Copyright Maven-Group 2009. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <MetaZKit/MZLogger.h>
#import <MetaZKit/MZVersion.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>

int main(int argc, const char *argv[])
{
    BOOL makeFileLog = YES;
    for(int i=0; i<argc; i++)
        if(strncmp(argv[i], "-l", 2)==0)
            makeFileLog = NO;
    
    if(makeFileLog)
    {
        NSArray *paths = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES);
        if([paths count] > 0)
        {
            NSString* directory = [[paths objectAtIndex:0] 
                stringByAppendingPathComponent:@"Logs"];
            NSString* path = [directory stringByAppendingPathComponent:@"MetaZ.log"];

            umask(022);
            [[NSFileManager defaultManager] createDirectoryAtPath:directory
                                      withIntermediateDirectories:YES
                                                       attributes:nil
                                                            error:NULL];
        
            // Send stderr & stdout to our file. If it can't be opened leave them as they are.
            int file = open([path fileSystemRepresentation], O_WRONLY | O_CREAT | O_APPEND, 0644);
            if(file >= 0)
            {
                dup2(file, STDERR_FILENO);
                dup2(file, STDOUT_FILENO);
                if(file > STDERR_FILENO)
                    close(file);
            }
        }
    }

    GTMLogger *logger = [GTMLogger sharedLogger];
    [logger setFormatter:[[MZLogStandardFormatter alloc] init]];
    [logger setWriter:[MZNSLogWriter logWriter]];
    [logger setFilter:[[GTMLogNoFilter alloc] init]];
    
    NSNumber* versionObj = [[NSUserDefaults standardUserDefaults] objectForKey:@"version"];
    NSInteger version;
    if(!versionObj)
    {
        version = 0;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    else
        version = [versionObj integerValue];

    NSBundle* bundle = [NSBundle mainBundle];
    NSString* dictPath;
    if ((dictPath = [bundle pathForResource:@"FactorySettings" ofType:@"plist"]))
    {
        NSMutableDictionary* dict = [[NSMutableDictionary alloc] initWithContentsOfFile:dictPath];
        [[NSUserDefaults standardUserDefaults] registerDefaults:dict];
    }
    
    if(version == 0)
    {
        NSNumber* whenDoneNum = [[NSUserDefaults standardUserDefaults] objectForKey:@"whenDoneAction"];
        if(whenDoneNum)
        {
            NSInteger whenDone = [whenDoneNum integerValue];
            if(whenDone < 0 || whenDone > 5)
                [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"enabledActionPlugins"];
            else
            {
                NSMutableArray* enabled = [NSMutableArray array];
                [enabled addObject:@"Update iTunes"];
                if(whenDone == 1 || whenDone == 3)
                    [enabled addObject:@"org.maven-group.metaz.plugin.AlertWindowPlugin"];
                if(whenDone == 4 || whenDone == 5)
                    [enabled addObject:@"Quit MetaZ"];
                if(whenDone == 2 || whenDone == 3 || whenDone == 5)
                    [enabled addObject:@"org.maven-group.metaz.plugin.OSXNotificationPlugin"];
                [[NSUserDefaults standardUserDefaults] setObject:enabled forKey:@"enabledActionPlugins"];
            }
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"whenDoneAction"];
        }
        version = 1;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    
    if(version == 1)
    {
        NSNumber* incomingVideoType = [[NSUserDefaults standardUserDefaults] objectForKey:@"incomingVideoType"];
        if(incomingVideoType && [incomingVideoType intValue] == MZHomeMovieVideoType)
            [[NSUserDefaults standardUserDefaults] setInteger:MZMovieVideoType forKey:@"incomingVideoType"];
        version = 2;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }

    if(version == 2 || version == 3)
    {
        NSArray* actions = [[NSUserDefaults standardUserDefaults] arrayForKey:@"enabledActionPlugins"];
        if([actions indexOfObject:@"org.maven-group.metaz.plugin.GrowlPlugin"] != NSNotFound)
        {
            NSMutableArray* enabled = [NSMutableArray arrayWithArray:actions];
            [enabled removeObject:@"org.maven-group.metaz.plugin.GrowlPlugin"];
            [enabled addObject:@"org.maven-group.metaz.plugin.OSXNotificationPlugin"];
            [[NSUserDefaults standardUserDefaults] setObject:enabled forKey:@"enabledActionPlugins"];
        }
        version = 4;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    if(version == 4)
    {
        NSArray* actions = [[NSUserDefaults standardUserDefaults] arrayForKey:@"enabledActionPlugins"];
        NSMutableArray* enabled = [NSMutableArray array];
        for (NSString* key in actions) {
            if([key isEqualToString:@"org.maven-group.metaz.plugin.OSXNotificationPlugin"]) {
                [enabled addObject:@"io.metaz.plugin.OSXNotification"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.plugin.AlertWindowPlugin"]) {
                [enabled addObject:@"io.metaz.plugin.AlertWindow"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.plugin.GrowlPlugin"]) {
            } else {
                [enabled addObject:key];
            }
        }
        [[NSUserDefaults standardUserDefaults] setObject:enabled forKey:@"enabledActionPlugins"];

        NSArray* plugins = [[NSUserDefaults standardUserDefaults] arrayForKey:@"disabledPlugins"];
        NSMutableArray* disabled = [NSMutableArray array];
        for (NSString* key in plugins) {
            if([key isEqualToString:@"org.maven-group.metaz.TheTVDBPlugin"]) {
                [disabled addObject:@"io.metaz.plugin.TheTVDB"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.TheTVDB"]) {
                [disabled addObject:@"io.metaz.plugin.TheTVDB"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.TheMovieDb"]) {
                [disabled addObject:@"io.metaz.plugin.TheMovieDb"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.TheMovieDbNG"]) {
                [disabled addObject:@"io.metaz.plugin.TheMovieDbNG"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.TheTVDB3"]) {
                [disabled addObject:@"io.metaz.plugin.TheTVDB3"];
            } else if ([key isEqualToString:@"org.maven-group.metaz.TagChimp"]) {
            } else {
                [disabled addObject:key];
            }
        }
        version = 5;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    if(version == 5)
    {
        NSArray* plugins = [[NSUserDefaults standardUserDefaults] arrayForKey:@"disabledPlugins"];
        NSMutableArray* disabled = [NSMutableArray array];
        if([disabled indexOfObject:@"io.metaz.plugin.TheMovieDb"] == NSNotFound)
        {
            [disabled addObject:@"io.metaz.plugin.TheMovieDb"];
        }
        if([plugins indexOfObject:@"io.metaz.plugin.TheTVDB"] == NSNotFound)
        {
            [disabled addObject:@"io.metaz.plugin.TheTVDB"];
        }
        [[NSUserDefaults standardUserDefaults] setObject:disabled forKey:@"disabledPlugins"];
        version = 6;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    if(version == 6)
    {
        // The legacy TheTVDB plugin has been removed and TheTVDB3 was
        // upgraded to the TheTVDB v4 API and renamed to TheTVDB. The new
        // TheTVDB plugin inherits the enabled state of TheTVDB3.
        NSArray* plugins = [[NSUserDefaults standardUserDefaults] arrayForKey:@"disabledPlugins"];
        NSMutableArray* disabled = [NSMutableArray array];
        BOOL tvdb3Disabled = NO;
        for (NSString* key in plugins) {
            if ([key isEqualToString:@"io.metaz.plugin.TheTVDB"]) {
                // State of the removed legacy plugin
            } else if ([key isEqualToString:@"io.metaz.plugin.TheTVDB3"]) {
                tvdb3Disabled = YES;
            } else {
                [disabled addObject:key];
            }
        }
        if (tvdb3Disabled) {
            [disabled addObject:@"io.metaz.plugin.TheTVDB"];
        }
        [[NSUserDefaults standardUserDefaults] setObject:disabled forKey:@"disabledPlugins"];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"TheTVDB3"];
        version = 7;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }
    if(version == 7)
    {
        // The legacy TheMovieDb plugin has been removed and TheMovieDbNG was
        // renamed to TheMovieDb. The new TheMovieDb plugin inherits the
        // enabled state of TheMovieDbNG.
        NSArray* plugins = [[NSUserDefaults standardUserDefaults] arrayForKey:@"disabledPlugins"];
        NSMutableArray* disabled = [NSMutableArray array];
        BOOL ngDisabled = NO;
        for (NSString* key in plugins) {
            if ([key isEqualToString:@"io.metaz.plugin.TheMovieDb"]) {
                // State of the removed legacy plugin
            } else if ([key isEqualToString:@"io.metaz.plugin.TheMovieDbNG"]) {
                ngDisabled = YES;
            } else {
                [disabled addObject:key];
            }
        }
        if (ngDisabled) {
            [disabled addObject:@"io.metaz.plugin.TheMovieDb"];
        }
        [[NSUserDefaults standardUserDefaults] setObject:disabled forKey:@"disabledPlugins"];
        version = 8;
        [[NSUserDefaults standardUserDefaults] setInteger:version forKey:@"version"];
    }

    NSString* lastRunVersionStr = [[NSUserDefaults standardUserDefaults] stringForKey:@"lastRunVersion"];
    MZVersion* lastRunVersion = nil;
    if (lastRunVersionStr) {
        lastRunVersion = [MZVersion versionWithString:lastRunVersionStr];
    }
    MZVersion* catalina = [MZVersion versionWithString:@"10.15.0"];
    MZVersion* system = [MZVersion systemVersion];
    if ([system isGreaterThanOrEqualTo:catalina] &&
        (!lastRunVersion || [lastRunVersion isLessThan:system]))
    {
        // Upgraded to Catalina
        NSArray* actions = [[NSUserDefaults standardUserDefaults] arrayForKey:@"enabledActionPlugins"];
        NSMutableArray* enabled = [NSMutableArray array];
        for (NSString* key in actions) {
            if([key isEqualToString:@"Add to iTunes"]) {
                [enabled addObject:@"Add to TV app"];
            } else if ([key isEqualToString:@"Update iTunes"]) {
                [enabled addObject:@"Update TV app"];
            } else {
                [enabled addObject:key];
            }
        }
        [[NSUserDefaults standardUserDefaults] setObject:enabled forKey:@"enabledActionPlugins"];
    }
    [[NSUserDefaults standardUserDefaults] setObject:system.description forKey:@"lastRunVersion"];

    return NSApplicationMain(argc,  argv);
}
