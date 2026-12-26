#import <AppKit/AppKit.h>

@interface P11DockPlugin : NSObject <NSDockTilePlugIn>
@property (strong) NSDockTile *tile;
@end

@implementation P11DockPlugin
- (void)setDockTile:(NSDockTile *)tile {
    self.tile = tile;
    NSDistributedNotificationCenter *center = NSDistributedNotificationCenter.defaultCenter;
    [center removeObserver:self];
    if (!tile) return;
    [center addObserver:self selector:@selector(refresh:) name:@"org.p11.dock-icon-changed" object:nil];
    [self refresh:nil];
}

- (void)refresh:(NSNotification *)notification {
    NSDockTile *tile = self.tile;
    NSURL *application = [NSBundle bundleForClass:self.class].bundleURL;
    for (NSInteger i = 0; i < 3; i++) application = application.URLByDeletingLastPathComponent;

    // The Dock hosts this plug-in in its own process. The launcher records the
    // cache location per app copy so isolated prefixes keep their own artwork.
    NSUserDefaults *locations = [[NSUserDefaults alloc] initWithSuiteName:@"org.p11.dock-icons"];
    NSString *file = [locations stringForKey:application.URLByResolvingSymlinksInPath.path];
    NSImage *image = file ? [[NSImage alloc] initWithContentsOfFile:file] : nil;
    if (image) {
        NSImageView *view = [NSImageView imageViewWithImage:image];
        view.frame = (NSRect){NSZeroPoint, tile.size};
        view.imageScaling = NSImageScaleProportionallyUpOrDown;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        tile.contentView = view;
    } else {
        tile.contentView = nil;
    }
    [tile display];
}
@end
