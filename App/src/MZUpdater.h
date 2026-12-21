#import <Cocoa/Cocoa.h>
#import <Sparkle/Sparkle.h>

// Shared Sparkle 2 controller for both the main menu and preferences nibs.
@interface MZUpdater : NSObject <SPUUpdaterDelegate>
@property(nonatomic) BOOL automaticallyChecksForUpdates;
@property(nonatomic) BOOL sendsSystemProfile;
- (IBAction)checkForUpdates:(id)sender;
@end
