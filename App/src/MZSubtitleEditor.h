#import <Cocoa/Cocoa.h>
@class FilesArrayController;
@interface MZSubtitleEditor : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
- (id)initWithTabView:(NSTabView *)tabs filesController:(FilesArrayController *)files;
@end
