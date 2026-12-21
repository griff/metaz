#import <Cocoa/Cocoa.h>
#import <MetaZKit/MetaZKit.h>

@interface MZPluginController (LoadingTests)
- (BOOL)loadPluginFromSource:(id)source error:(NSError **)error;
@end

static void check(BOOL condition, NSString *message) {
    if(!condition) { NSLog(@"FAIL: %@",message); exit(1); }
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    MZPluginController *controller=[[MZPluginController alloc] init];
    // Exercise only the copied production providers, without discovering or
    // loading plug-ins from the user's Application Support directory.
    [controller setValue:[NSMutableArray array] forKey:@"loadedPlugins"];
    NSFileManager *files=NSFileManager.defaultManager;
    NSString *external=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    for(NSString *name in @[@"TheTVDB",@"TheMovieDb"]) {
        NSString *path=[NSBundle.mainBundle.builtInPlugInsPath stringByAppendingPathComponent:
            [name stringByAppendingPathExtension:@"mzsearchprovider"]];
        NSBundle *bundle=[NSBundle bundleWithPath:path];
        check(bundle!=nil,@"renamed provider exists in the test application");
        NSError *error=nil;
        check([controller loadPluginFromSource:bundle error:&error],error.localizedDescription);
        MZSearchProviderPlugin *provider=(id)[controller.loadedPlugins lastObject];
        check([provider.identifier isEqual:bundle.bundleIdentifier],@"bundled provider is retained by the controller");
        check([provider menuForResult:nil].numberOfItems==3,@"loaded provider has all browser actions");
    }
    for(NSString *name in @[@"TheTVDB",@"TheMovieDb",@"TheTVDB3",@"TheMovieDbNG"]) {
        NSString *contents=[[external stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"mzsearchprovider"]]
            stringByAppendingPathComponent:@"Contents"];
        check([files createDirectoryAtPath:contents withIntermediateDirectories:YES attributes:nil error:NULL],@"external fixture directory");
        [@{@"CFBundleIdentifier":[@"io.metaz.plugin." stringByAppendingString:name],@"CFBundlePackageType":@"BNDL"}
            writeToFile:[contents stringByAppendingPathComponent:@"Info.plist"] atomically:YES];
        NSBundle *bundle=[NSBundle bundleWithPath:contents.stringByDeletingLastPathComponent];
        NSError *error=nil;
        check(![controller loadPluginFromSource:bundle error:&error] && error!=nil,@"obsolete external provider is rejected");
        check(!bundle.loaded,@"obsolete provider code was never loaded");
    }
    [files removeItemAtPath:external error:NULL];
    puts("Provider loading passed (bundled renamed providers, browser actions, obsolete external providers rejected).");
} return 0; }
