//
//  SearchController.m
//  MetaZ
//
//  Created by Brian Olsen on 07/11/12.
//  Copyright 2012 Maven-Group. All rights reserved.
//

#import "SearchController.h"
#import "MZMetaSearcher.h"
#import "FakeSearchResult.h"
#import "SearchMeta.h"
#import "UndoTableView.h"

static NSString *MZResultProviderName(id result) {
    if(![result respondsToSelector:@selector(owner)]) return @"File metadata";
    MZPlugin *provider=[result owner];
    id name=[[provider bundle] objectForInfoDictionaryKey:@"MZProviderAttributionName"];
    if(![name isKindOfClass:[NSString class]] || ![name length]) name=[provider label];
    return [name isKindOfClass:[NSString class]] && [name length] ? name : @"Unknown provider";
}
static NSURL *MZResultProviderWebsite(id result) {
    if(![result respondsToSelector:@selector(owner)]) return nil;
    MZPlugin *provider=[result owner];
    id value=[[provider bundle] objectForInfoDictionaryKey:@"MZProviderWebsite"];
    if(![value isKindOfClass:[NSString class]]) return nil;
    NSURL *url=[NSURL URLWithString:value];
    return url.host.length && ([@"https" isEqual:url.scheme.lowercaseString] || [@"http" isEqual:url.scheme.lowercaseString]) ? url : nil;
}

@interface MZProviderSortDescriptor : NSSortDescriptor @end
@implementation MZProviderSortDescriptor
- (NSComparisonResult)compareObject:(id)first toObject:(id)second {
    NSComparisonResult order=[MZResultProviderName(first) localizedStandardCompare:MZResultProviderName(second)];
    if(order==NSOrderedSame) return [[MZMetaSearcher sharedSearcher] compareResult:first toResult:second];
    return self.ascending ? order : -order;
}
- (id)reversedSortDescriptor {
    return [[MZProviderSortDescriptor alloc] initWithKey:self.key ascending:!self.ascending];
}
@end

// Keep source links on the result that supplied the metadata, including unselected rows.
@interface MZSearchResultsTableView : UndoTableView
@property(nonatomic, assign) NSArrayController *sourceController;
@end
@implementation MZSearchResultsTableView
- (void)mouseDown:(NSEvent *)event {
    NSPoint point=[self convertPoint:event.locationInWindow fromView:nil];
    NSInteger row=[self rowAtPoint:point], column=[self columnAtPoint:point];
    NSArray *results=self.sourceController.arrangedObjects;
    if(row>=0 && (NSUInteger)row<results.count && column>=0 &&
       [((NSTableColumn *)self.tableColumns[column]).identifier isEqual:@"src"]) {
        NSURL *url=MZResultProviderWebsite(results[row]);
        if(url) {
            [self selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
            [[NSWorkspace sharedWorkspace] openURL:url]; return;
        }
    }
    [super mouseDown:event];
}
@end

@interface SearchController ()
- (void)updateSearchMenu;
- (void)doSearch:(BOOL)force;
- (void)configureSourceLinks;
@end


@implementation SearchController
@synthesize arrayController;
@synthesize filesController;
@synthesize searchField;
@synthesize searchIndicator;
@synthesize placeholder;

- (id)initWithCoder:(NSCoder *)decoder
{
    self = [super initWithCoder:decoder];
    if(self)
    {
        activeProfile = [SearchProfile unknownTypeProfile];
        [activeProfile gtm_addObserver:self
                            forKeyPath:@"searchTerms"
                              selector:@selector(changedSearchTerms:)
                              userInfo:nil
                               options:0];
    }
    return self;
}

- (id)init
{
    self = [super init];
    if(self)
    {
        activeProfile = [SearchProfile unknownTypeProfile];
        [activeProfile gtm_addObserver:self
                            forKeyPath:@"searchTerms"
                              selector:@selector(changedSearchTerms:)
                              userInfo:nil
                               options:0];
    }
    return self;
}

- (id)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if(self)
    {
        activeProfile = [SearchProfile unknownTypeProfile];
        [activeProfile gtm_addObserver:self
                            forKeyPath:@"searchTerms"
                              selector:@selector(changedSearchTerms:)
                              userInfo:nil
                               options:0];
    }
    return self;
}

-(void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [filesController gtm_removeObserver:self
                             forKeyPath:@"selection.pure.videoType"
                               selector:@selector(changedVideoType:)];
    [activeProfile gtm_removeObserver:self
                           forKeyPath:@"searchTerms"
                             selector:@selector(changedSearchTerms:)];
}

-(void)awakeFromNib
{   
    if(!searchField)
    {
        [[NSNotificationCenter defaultCenter]
            addObserver:self
               selector:@selector(finishedSearch:)
                   name:MZSearchFinishedNotification
                 object:nil];

        [[MZPluginController sharedInstance] setDelegate:self];
    
        [[MZMetaSearcher sharedSearcher] setFakeResult:[FakeSearchResult resultWithController:filesController]];

        [filesController gtm_addObserver:self
                              forKeyPath:@"selection.pure.videoType"
                                selector:@selector(changedVideoType:)
                                userInfo:nil
                                 options:0];
                      
        NSView* view = [self view];
        [placeholder addSubview:view];
        [view setFrame: [placeholder bounds]];
        [view setNeedsDisplay:YES];
    }
    else {
        [self updateSearchMenu];
        [self configureSourceLinks];
    }
}

- (void)configureSourceLinks
{
    NSView *content=[(NSBox *)[self view] contentView];
    for(NSView *child in [content subviews]) {
        if([child isKindOfClass:[NSScrollView class]]) {
            MZSearchResultsTableView *table=(MZSearchResultsTableView *)[(NSScrollView *)child documentView];
            table.sourceController=arrayController; table.delegate=self;
            NSTableColumn *source=[table tableColumnWithIdentifier:@"src"];
            source.headerToolTip=NSLocalizedString(@"Sort by metadata provider; click again to reverse the order.", @"Source column header help");
            source.sortDescriptorPrototype=[[MZProviderSortDescriptor alloc] initWithKey:@"self" ascending:YES];
        }
    }
}

- (NSString *)tableView:(NSTableView *)table toolTipForCell:(NSCell *)cell rect:(NSRectPointer)rect tableColumn:(NSTableColumn *)column row:(NSInteger)row mouseLocation:(NSPoint)point {
    NSArray *results=arrayController.arrangedObjects;
    if(row<0 || (NSUInteger)row>=results.count || ![column.identifier isEqual:@"src"]) return nil;
    id result=results[row]; NSURL *url=MZResultProviderWebsite(result);
    return url ? [NSString stringWithFormat:@"%@ — click to visit %@",MZResultProviderName(result),url.absoluteString] : MZResultProviderName(result);
}

- (NSString *)nibName
{
    return @"SearchView";
}

- (IBAction)selectNextResult:(id)sender {
    if(![filesController commitEditing])
        [filesController discardEditing];
    [arrayController selectNext:sender];
}

- (IBAction)selectPreviousResult:(id)sender {
    if(![filesController commitEditing])
        [filesController discardEditing];
    [arrayController selectPrevious:sender];
}

- (IBAction)startSearch:(id)sender;
{
    [self doSearch:YES];
}

- (IBAction)applyResult:(id)sender;
{
    id selection = [arrayController valueForKeyPath:@"selection.self"];
    if(![selection isKindOfClass:[MZSearchResult class]])
        return;
        
    [filesController apply:[selection values]];
}

- (void)doSearch:(BOOL)force
{
    if(![filesController commitEditing])
        [filesController discardEditing];
        
    NSString* term = [[searchField stringValue] 
        stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
    NSMutableDictionary* dict = [activeProfile searchTerms:term];
    
    if(!force && currentSearchTerms && [dict isEqualToDictionary:currentSearchTerms])
        return;
        
    currentSearchTerms = dict;
    
    [searchIndicator startAnimation:searchField];
    [arrayController setSortDescriptors:nil];
    searches++;
    MZLoggerInfo(@"Starting search %ld", (long)searches);
    [[MZMetaSearcher sharedSearcher] startSearchWithData:dict];
}

- (void)updateSearchMenu
{
    SearchProfile* profile;
    
    id videoType = [filesController protectedValueForKeyPath:@"selection.pure.videoType"];
    MZVideoType vt;
    MZTag* tag = [MZTag tagForIdentifier:MZVideoTypeTagIdent];
    [tag convertObject:videoType toValue:&vt];
    switch (vt) {
        case MZMovieVideoType:
            if([[activeProfile identifier] isEqual:@"movie"])
                profile = activeProfile;
            else
                profile = [SearchProfile movieProfile];
            break;
        case MZTVShowVideoType:
            if([[activeProfile identifier] isEqual:@"tvShow"])
                profile = activeProfile;
            else
                profile = [SearchProfile tvShowProfile];
            break;
        default:
            if([[activeProfile identifier] isEqual:@"unknown"])
                profile = activeProfile;
            else
                profile = [SearchProfile unknownTypeProfile];
            break;
    }
    [activeProfile gtm_removeObserver:self
                           forKeyPath:@"searchTerms"
                             selector:@selector(changedSearchTerms:)];
    activeProfile = profile;
    [activeProfile setCheckObject:filesController withPrefix:@"selection.pure."];
    [activeProfile gtm_addObserver:self
                        forKeyPath:@"searchTerms"
                          selector:@selector(changedSearchTerms:)
                          userInfo:nil
                           options:0];

    NSMenu* menu = [[NSMenu alloc] initWithTitle:
        NSLocalizedString(@"Search terms", @"Search menu title")];
    [menu addItemWithTitle:[menu title] action:nil keyEquivalent:@""];
    NSInteger i = 0;
    for(NSString* tagId in [profile tags])
    {
        if(![tagId isEqual:MZVideoTypeTagIdent])
        {
            MZTag* tag = [MZTag tagForIdentifier:tagId];
            NSMenuItem* item = [[NSMenuItem alloc] initWithTitle:[tag localizedName]
                action:@selector(switchItem:) keyEquivalent:@""];
            [item setTarget:profile];
            [item setTag:i];
            [item setState:NSOnState];
            [item setIndentationLevel:1];
            [menu addItem:item];
        }
        i++;
    }
    id searchCell = [searchField cell];
    [searchCell setSearchMenuTemplate:menu];
        
    NSString* prefix = @"selection.pure.";
    id mainValue = @"";
    if([profile mainTag])
    {
        mainValue = [filesController protectedValueForKeyPath:
            [prefix stringByAppendingString:[profile mainTag]]];
    
        if(mainValue == nil || mainValue == [NSNull null] || mainValue == NSMultipleValuesMarker ||
            mainValue == NSNoSelectionMarker || mainValue == NSNotApplicableMarker)
        {
            mainValue = @"";
        }
    }
    [searchField setStringValue:mainValue];

    if([[NSUserDefaults standardUserDefaults] boolForKey:@"autoSearch"])
    {
        [self doSearch:NO];
    }
}

- (void)changedSearchTerms:(GTMKeyValueChangeNotification *)notification
{
    if([notification object] == activeProfile)
        [self startSearch:self];
}

- (void)changedVideoType:(GTMKeyValueChangeNotification *)notification
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateSearchMenu) object:nil];
    [self performSelector:@selector(updateSearchMenu) withObject:nil afterDelay:0.001];
}

- (void)finishedSearch:(NSNotification *)note
{
    searches--;
    MZLoggerDebug(@"Finished search %ld", (long)searches);
    if(searches <= 0)
        [searchIndicator stopAnimation:self];
}

#pragma mark - user interface validation

- (BOOL)validateUserInterfaceItem:(id < NSValidatedUserInterfaceItem >)anItem
{
    SEL action = [anItem action];
    if(action == @selector(applyResult:))
    {
        id selection = [arrayController protectedValueForKeyPath:@"selection.self"];
        if(![selection isKindOfClass:[MZSearchResult class]])
            return NO;
        
        if(![filesController canApply:[selection values]])
            return NO;
        return [[[self view] window] isKeyWindow];
    }
    if(action == @selector(startSearch:))
        return [filesController selectionIndex] != NSNotFound;
    if(action == @selector(selectNextResult:))
        return [arrayController canSelectNext];
    if(action == @selector(selectPreviousResult:))
        return [arrayController canSelectPrevious];
    return YES;
}

#pragma mark - as MZPluginControllerDelegate

- (id<MetaData>)pluginController:(MZPluginController *)controller
        extraMetaDataForProvider:(MZDataProviderPlugin *)provider
                          loaded:(MetaLoaded*)loaded
{
    return [[SearchMeta alloc] initWithProvider:loaded controller:arrayController];
}

@end
