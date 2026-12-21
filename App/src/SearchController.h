//
//  SearchController.h
//  MetaZ
//
//  Created by Brian Olsen on 07/11/12.
//  Copyright 2012 Maven-Group. All rights reserved.
//

#import <Cocoa/Cocoa.h>
#import <MetaZKit/MZPluginController.h>
#import "FilesArrayController.h"
#import "SearchProfile.h"

@interface SearchController : NSViewController <NSUserInterfaceValidations,MZPluginControllerDelegate,NSTableViewDelegate>
{
    FilesArrayController* filesController;
    NSArrayController* arrayController;
    NSSearchField* searchField;
    NSProgressIndicator* searchIndicator;
    SearchProfile* activeProfile;
    NSInteger searches;
    NSView* placeholder;
    NSDictionary* currentSearchTerms;
}
@property (nonatomic, strong) IBOutlet NSArrayController* arrayController;
@property (nonatomic, strong) IBOutlet FilesArrayController* filesController;
@property (nonatomic, strong) IBOutlet NSSearchField* searchField;
@property (nonatomic, strong) IBOutlet NSProgressIndicator* searchIndicator;
@property (nonatomic, strong) IBOutlet NSView* placeholder;

- (IBAction)startSearch:(id)sender;
- (IBAction)selectNextResult:(id)sender;
- (IBAction)selectPreviousResult:(id)sender;
- (IBAction)applyResult:(id)sender;

@end
