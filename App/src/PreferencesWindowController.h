//
//  PreferencesWindowController.h
//  MetaZ
//
//  Created by Brian Olsen on 27/09/09.
//  Copyright 2009 Maven-Group. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <MetaZKit/MetaZKit.h>

@interface PreferencesWindowController : NSWindowController {
    NSToolbarItem* pluginsButton;
    NSToolbarItem* foldersButton;
    NSView* generalView;
    NSView* fileView;
    NSView* pluginsView;
    NSToolbar* toolbar;
    NSArray* views;
    NSArrayController* pluginsController;
    NSView* pluginSettingsView;
    __weak MZPlugin* displayedPlugin;
    BOOL observingPlugins;
}
@property (nonatomic,retain) IBOutlet NSToolbarItem* pluginsButton;
@property (nonatomic,retain) IBOutlet NSToolbarItem* foldersButton;
@property (nonatomic,retain) IBOutlet NSView* generalView;
@property (nonatomic,retain) IBOutlet NSView* fileView;
@property (nonatomic,retain) IBOutlet NSView* pluginsView;
@property (nonatomic,retain) IBOutlet NSArrayController* pluginsController;
@property (nonatomic,retain) IBOutlet NSView* pluginSettingsView;

- (id)init;

- (IBAction)clearGenres:(id)sender;
- (IBAction)clearAlerts:(id)sender;

- (IBAction)selectTabFromTag:(id)sender;
- (IBAction)addPlugin:(id)sender;
- (IBAction)removePlugin:(id)sender;

- (MZPluginController *)pluginController;
- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)toolbar;

@end
