#import "MZUpdater.h"

@implementation MZUpdater
static SPUStandardUpdaterController *controller;
static BOOL started;
- (BOOL)isConfigured {
    NSBundle *bundle=[NSBundle mainBundle];
    return [[bundle objectForInfoDictionaryKey:@"SUPublicEDKey"] length]>0 &&
        [[bundle objectForInfoDictionaryKey:@"SUFeedURL"] length]>0;
}
- (id)init {
    self=[super init];
    if(self && !controller)
        controller=[[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO updaterDelegate:self userDriverDelegate:nil];
    return self;
}
- (void)awakeFromNib {
    if(!started && self.isConfigured) { started=YES; [controller startUpdater]; }
}
- (BOOL)automaticallyChecksForUpdates { return self.isConfigured && controller.updater.automaticallyChecksForUpdates; }
- (void)setAutomaticallyChecksForUpdates:(BOOL)value {
    if(self.isConfigured) controller.updater.automaticallyChecksForUpdates=value;
}
- (BOOL)sendsSystemProfile { return controller.updater.sendsSystemProfile; }
- (void)setSendsSystemProfile:(BOOL)value { controller.updater.sendsSystemProfile=value; }
- (IBAction)checkForUpdates:(id)sender {
    if(self.isConfigured) { [controller checkForUpdates:sender]; return; }
    NSAlert *alert=[[NSAlert alloc] init];
    alert.messageText=@"Updates are not configured for this build";
    alert.informativeText=@"This locally built copy has no publisher update feed. You can download a newer release or rebuild from updated source.";
    [alert runModal];
}
- (BOOL)validateMenuItem:(NSMenuItem *)item { return !self.isConfigured || controller.updater.canCheckForUpdates; }
- (BOOL)updater:(SPUUpdater *)updater shouldProceedWithUpdate:(SUAppcastItem *)item updateCheck:(SPUUpdateCheck)check error:(NSError **)error {
    // MetaZ distributes app archives only. Reject installer packages (GHSA-gcjm-h3jh-p2vc).
    if([item.installationType isEqualToString:@"application"]) return YES;
    if(error) *error=[NSError errorWithDomain:@"MetaZ.Updater" code:1
        userInfo:@{NSLocalizedDescriptionKey:@"This update is not an application archive. Download the application directly from its publisher."}];
    return NO;
}
@end
