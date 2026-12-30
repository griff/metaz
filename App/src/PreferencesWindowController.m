//
//  PreferencesWindowController.m
//  MetaZ
//
//  Created by Brian Olsen on 27/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import "PreferencesWindowController.h"

static void* PluginSelectionContext = &PluginSelectionContext;

@interface PreferencesWindowController ()

- (void)updatePluginSettings;
- (void)showPluginSettings:(NSView *)view;
- (void)showNoPluginSettings;

@end

@implementation PreferencesWindowController
@synthesize pluginsButton;
@synthesize foldersButton;
@synthesize generalView;
@synthesize fileView;
@synthesize pluginsView;
@synthesize pluginsController;
@synthesize pluginSettingsView;

- (id)init
{
    return [super initWithWindowNibName:@"PreferencesWindow"];
}

- (void)dealloc
{
    if(observingPlugins)
        [pluginsController removeObserver:self forKeyPath:@"selectedObjects" context:PluginSelectionContext];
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

    if(!observingPlugins)
    {
        NSSortDescriptor* byLabel = [NSSortDescriptor sortDescriptorWithKey:@"label"
                                                                  ascending:YES
                                                                   selector:@selector(localizedStandardCompare:)];
        [pluginsController setSortDescriptors:[NSArray arrayWithObject:byLabel]];
        [pluginsController setSelectionIndex:0];

        observingPlugins = YES;
        [pluginsController addObserver:self
                            forKeyPath:@"selectedObjects"
                               options:NSKeyValueObservingOptionInitial
                               context:PluginSelectionContext];
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
    if(context == PluginSelectionContext)
        [self updatePluginSettings];
    else
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

#pragma mark - Plug-in settings

- (void)updatePluginSettings
{
    NSArray* selected = [pluginsController selectedObjects];
    MZPlugin* plugin = [selected count] == 1 ? [selected objectAtIndex:0] : nil;
    // The selection is also reported as changed when the list is reloaded
    if(plugin && plugin == displayedPlugin)
        return;

    // Finish any edit in the old settings so that it is saved
    NSResponder* responder = [[self window] firstResponder];
    if([responder isKindOfClass:[NSView class]] && [(NSView *)responder isDescendantOf:pluginSettingsView])
        [[self window] makeFirstResponder:nil];

    [pluginSettingsView setSubviews:[NSArray array]];
    displayedPlugin = plugin;
    if(!plugin)
        return;

    NSView* view = [plugin loadPreferencesView];
    if(view)
        [self showPluginSettings:view];
    else
        [self showNoPluginSettings];
}

- (void)showPluginSettings:(NSView *)view
{
    NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:[pluginSettingsView bounds]];
    [scroll setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
    [scroll setDrawsBackground:NO];
    [scroll setAutohidesScrollers:YES];
    [scroll setHasVerticalScroller:YES];
    [scroll setHasHorizontalScroller:YES];

    // Views made in code can use Auto Layout and have no frame of their own.
    // Fill the pane, and scroll when the settings need more room than that.
    [view setTranslatesAutoresizingMaskIntoConstraints:YES];
    NSSize available = [scroll contentSize];
    NSSize fitting = [view fittingSize];
    NSSize size = [view frame].size;
    size.width = MAX(size.width, fitting.width);
    size.height = MAX(size.height, fitting.height);
    NSUInteger mask = NSViewNotSizable;
    if(size.width <= available.width)
    {
        size.width = available.width;
        mask |= NSViewWidthSizable;
    }
    if(size.height <= available.height)
    {
        size.height = available.height;
        mask |= NSViewHeightSizable;
    }
    [view setFrame:NSMakeRect(0, 0, size.width, size.height)];
    [view setAutoresizingMask:mask];

    [pluginSettingsView addSubview:scroll];
    [scroll setDocumentView:view];
    [scroll tile];
    // Start at the top, which is the far end in views that are not flipped
    [view scrollPoint:NSMakePoint(0, [view isFlipped] ? 0 : size.height)];
}

- (void)showNoPluginSettings
{
    NSTextField* label = [NSTextField labelWithString:
        NSLocalizedString(@"This plug-in has no settings.", @"Plug-in settings placeholder")];
    [label setTextColor:[NSColor secondaryLabelColor]];
    [label setAlignment:NSTextAlignmentCenter];
    NSRect bounds = [pluginSettingsView bounds];
    CGFloat height = [label frame].size.height;
    [label setFrame:NSMakeRect(0, floor((bounds.size.height-height)/2), bounds.size.width, height)];
    [label setAutoresizingMask:NSViewWidthSizable|NSViewMinYMargin|NSViewMaxYMargin];
    [pluginSettingsView addSubview:label];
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

- (MZPluginController *)pluginController
{
    return [MZPluginController sharedInstance];
}

- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)theToolbar
{
    return [[theToolbar items] arrayByPerformingSelector:@selector(itemIdentifier)];
}

@end
