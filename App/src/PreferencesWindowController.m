//
//  PreferencesWindowController.m
//  MetaZ
//
//  Created by Brian Olsen on 27/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "PreferencesWindowController.h"

static void *MZPluginDetailsContext=&MZPluginDetailsContext;
@interface MZPluginDetailsDocument : NSView
@end
@implementation MZPluginDetailsDocument
- (BOOL)isFlipped { return YES; }
@end

@implementation PreferencesWindowController
@synthesize pluginsButton;
@synthesize foldersButton;
@synthesize generalView;
@synthesize fileView;
@synthesize pluginsView;
@synthesize pluginsController;
@synthesize pluginDetailView;

- (id)init
{
    return [super initWithWindowNibName:@"PreferencesWindow"];
}

- (void)dealloc
{
    if(observingPlugins) [pluginsController removeObserver:self forKeyPath:@"selectedObjects" context:MZPluginDetailsContext];
}

- (void)awakeFromNib
{
    views = [[NSArray alloc] initWithObjects:generalView, fileView, pluginsView, nil];
    [pluginsButton setImage:[[NSWorkspace sharedWorkspace] iconForFileType:@"mzactions"]];
    [foldersButton setImage:[[NSWorkspace sharedWorkspace] iconForFileType:(NSString*)kUTTypeFolder]];
    toolbar = [pluginsButton toolbar];
    
    int idx = [[NSUserDefaults standardUserDefaults] integerForKey:@"selectedPreferenceItem"];
    if(idx<0 || idx>=[views count])
        idx = 0;
    
    NSString* ident = [[[toolbar items] objectAtIndex:idx] itemIdentifier];
    [toolbar setSelectedItemIdentifier:ident];
    NSView* view = [views objectAtIndex:idx];
    NSSize size = [view frame].size;
    [[self window] setContentView:view];
    [[self window] setContentSize:size];
    observingPlugins=YES;
    [pluginsController addObserver:self forKeyPath:@"selectedObjects" options:NSKeyValueObservingOptionInitial context:MZPluginDetailsContext];
}

- (NSTextField *)addDetailText:(NSString *)text font:(NSFont *)font inView:(NSView *)document y:(CGFloat *)y width:(CGFloat)width {
    NSTextField *label=[NSTextField wrappingLabelWithString:text];
    label.font=font; label.selectable=YES; label.allowsEditingTextAttributes=YES;
    CGFloat height=ceil([label.cell cellSizeForBounds:NSMakeRect(0,0,width,CGFLOAT_MAX)].height);
    label.frame=NSMakeRect(16,*y,width,MAX(height,18));
    [document addSubview:label]; *y=NSMaxY(label.frame)+12; return label;
}

- (void)showPluginDetails {
    for(NSView *child in [pluginDetailView.subviews copy]) [child removeFromSuperview];
    NSScrollView *scroll=[[NSScrollView alloc] initWithFrame:pluginDetailView.bounds];
    scroll.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    scroll.hasVerticalScroller=YES; scroll.hasHorizontalScroller=YES; scroll.autohidesScrollers=YES;
    scroll.drawsBackground=NO; [pluginDetailView addSubview:scroll];
    NSView *document=[[MZPluginDetailsDocument alloc] initWithFrame:scroll.bounds];
    scroll.documentView=document;
    CGFloat width=MAX(120,scroll.contentSize.width-32), y=16;
    MZPlugin *plugin=pluginsController.selectedObjects.count==1 ? pluginsController.selectedObjects.firstObject : nil;
    if(!plugin) {
        [self addDetailText:@"Select a plug-in to view its settings and credits." font:[NSFont systemFontOfSize:13] inView:document y:&y width:width];
    } else {
        NSBundle *bundle=plugin.bundle;
        [self addDetailText:plugin.label font:[NSFont boldSystemFontOfSize:17] inView:document y:&y width:width];
        NSString *version=[bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        if(version.length) [self addDetailText:[@"Version " stringByAppendingString:version] font:[NSFont systemFontOfSize:11] inView:document y:&y width:width];
        NSString *role=@"Adds actions or integrations to MetaZ.";
        if([plugin isKindOfClass:[MZSearchProviderPlugin class]]) role=@"Provides metadata search results.";
        else if([plugin isKindOfClass:[MZDataProviderPlugin class]]) role=@"Reads and writes metadata in your files.";
        [self addDetailText:role font:[NSFont systemFontOfSize:13] inView:document y:&y width:width];
        NSString *credit=[bundle objectForInfoDictionaryKey:@"MZProviderAttributionText"];
        NSString *copyright=[bundle objectForInfoDictionaryKey:@"NSHumanReadableCopyright"];
        NSString *website=[bundle objectForInfoDictionaryKey:@"MZProviderWebsite"];
        NSString *artwork=[bundle objectForInfoDictionaryKey:@"MZProviderAttributionLogo"];
        if(credit.length || copyright.length || website.length)
            [self addDetailText:@"Credits" font:[NSFont boldSystemFontOfSize:13] inView:document y:&y width:width];
        NSImage *logo=nil;
        if(artwork.length) {
            NSString *path=[bundle pathForResource:artwork.stringByDeletingPathExtension ofType:artwork.pathExtension];
            if(!path) path=[[NSBundle mainBundle] pathForResource:artwork.stringByDeletingPathExtension ofType:artwork.pathExtension];
            if(path) logo=[[NSImage alloc] initWithContentsOfFile:path];
        } else if([plugin isKindOfClass:[MZSearchProviderPlugin class]]) logo=[(MZSearchProviderPlugin *)plugin icon];
        if(logo.size.width>0 && logo.size.height>0) {
            CGFloat scale=MIN(1,MIN(width/logo.size.width,52/logo.size.height));
            NSImageView *image=[NSImageView imageViewWithImage:logo];
            image.imageScaling=NSImageScaleProportionallyDown; image.imageAlignment=NSImageAlignLeft;
            image.frame=NSMakeRect(16,y,logo.size.width*scale,logo.size.height*scale);
            [document addSubview:image]; y=NSMaxY(image.frame)+12;
        }
        if(credit.length) [self addDetailText:credit font:[NSFont systemFontOfSize:13] inView:document y:&y width:width];
        if(copyright.length) [self addDetailText:copyright font:[NSFont systemFontOfSize:11] inView:document y:&y width:width];
        NSURL *url=website.length ? [NSURL URLWithString:website] : nil;
        if(url.host.length && ([@"https" isEqual:url.scheme.lowercaseString] || [@"http" isEqual:url.scheme.lowercaseString])) {
            NSTextField *link=[self addDetailText:website font:[NSFont systemFontOfSize:13] inView:document y:&y width:width];
            link.attributedStringValue=[[NSAttributedString alloc] initWithString:website attributes:@{
                NSLinkAttributeName:url, NSFontAttributeName:[NSFont systemFontOfSize:13]}];
        }
        // Preserve plug-ins' existing custom settings views below their credits.
        NSView *settings=[plugin preferencesView];
        if(!settings && ([bundle pathForResource:[plugin preferencesNibName] ofType:@"nib"] ||
           [plugin methodForSelector:@selector(loadPreferencesView)]!=[MZPlugin instanceMethodForSelector:@selector(loadPreferencesView)]))
            settings=[plugin loadPreferencesView];
        if(settings) {
            [self addDetailText:@"Settings" font:[NSFont boldSystemFontOfSize:13] inView:document y:&y width:width];
            NSSize size=settings.frame.size; size.height=MAX(40,size.height); size.width=MAX(width,size.width);
            [settings removeFromSuperview]; settings.frame=NSMakeRect(16,y,size.width,size.height);
            [document addSubview:settings]; y=NSMaxY(settings.frame)+12;
            document.frame=NSMakeRect(0,0,MAX(scroll.contentSize.width,size.width+32),scroll.contentSize.height);
        }
    }
    NSRect frame=document.frame; frame.size.height=MAX(y+4,scroll.contentSize.height); document.frame=frame;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if(context==MZPluginDetailsContext) [self showPluginDetails];
    else [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (IBAction)clearGenres:(id)sender
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"genres"];
}

- (IBAction)clearAlerts:(id)sender
{
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"alerts"];
}

- (IBAction)selectTabFromTag:(id)sender
{
    [[self window] setTitle:[sender label]];
    int tag = [sender tag];
    
    [[NSUserDefaults standardUserDefaults] setInteger:tag forKey:@"selectedPreferenceItem"];
    
    NSView* view = [views objectAtIndex:tag];
    NSSize size = [view frame].size;
    NSSize contentSize = [[[self window] contentView] frame].size;
    NSRect frame = [[self window] frame];
    
    frame.origin.y += frame.size.height;
    frame.size.height = frame.size.height - contentSize.height + size.height;
    frame.size.width = frame.size.width - contentSize.width + size.width;
    frame.origin.y -= frame.size.height;
    [[self window] setContentView:view];
    [[self window] setFrame:frame display:YES animate:YES];
}

- (IBAction)addPlugin:(id)sender
{
}

- (IBAction)removePlugin:(id)sender
{
}

- (MZPluginController *)pluginController
{
    return [MZPluginController sharedInstance];
}

- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)theToolbar
{
    return [[theToolbar items] arrayByPerformingSelector:@selector(itemIdentifier)];
}

@end
