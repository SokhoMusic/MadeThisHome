#import "Updater.h"
#import <Cocoa/Cocoa.h>
#import <Sparkle/Sparkle.h>

// This driver is created only after the user presses Update.
@interface HomeUpdateDriver : NSObject <SPUUserDriver>
@property(nonatomic,strong) SPUUpdater *engine;
@property(nonatomic,strong) NSWindow *window;
@property(nonatomic,strong) NSTextField *label;
@property(nonatomic) BOOL requested;
@end
@implementation HomeUpdateDriver
- (void)status:(NSString *)message {
    if (!self.window) {
        self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,350,84) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        self.window.title = @"Made This Home";
        self.window.releasedWhenClosed = NO;
        self.label = [NSTextField labelWithString:@""];
        self.label.frame = NSMakeRect(18,26,314,26);
        self.label.alignment = NSTextAlignmentCenter;
        [self.window.contentView addSubview:self.label];
        [self.window center];
    }
    self.label.stringValue = message;
    [self.window makeKeyAndOrderFront:nil];
}
- (void)showUpdatePermissionRequest:(SPUUpdatePermissionRequest *)req reply:(void (^)(SUUpdatePermissionResponse *))reply {
    reply([[SUUpdatePermissionResponse alloc] initWithAutomaticUpdateChecks:NO sendSystemProfile:NO]);
}
- (void)showUserInitiatedUpdateCheckWithCancellation:(void (^)(void))cancel { [self status:@"Проверяем обновление…"]; }
- (void)showUpdateFoundWithAppcastItem:(SUAppcastItem *)item state:(SPUUserUpdateState *)state reply:(void (^)(SPUUserUpdateChoice))reply {
    reply(self.requested && !item.informationOnlyUpdate ? SPUUserUpdateChoiceInstall : SPUUserUpdateChoiceDismiss);
}
- (void)showUpdateReleaseNotesWithDownloadData:(SPUDownloadData *)data {}
- (void)showUpdateReleaseNotesFailedToDownloadWithError:(NSError *)error {}
- (void)showUpdateNotFoundWithError:(NSError *)error acknowledgement:(void (^)(void))ack { [self showUpdaterError:error acknowledgement:ack]; }
- (void)showUpdaterError:(NSError *)error acknowledgement:(void (^)(void))ack {
    [self.window orderOut:nil];
    [[NSAlert alertWithError:error] runModal];
    ack();
}
- (void)showDownloadInitiatedWithCancellation:(void (^)(void))cancel { [self status:@"Загружаем обновление…"]; }
- (void)showDownloadDidReceiveExpectedContentLength:(uint64_t)length {}
- (void)showDownloadDidReceiveDataOfLength:(uint64_t)length {}
- (void)showDownloadDidStartExtractingUpdate { [self status:@"Проверяем и распаковываем…"]; }
- (void)showExtractionReceivedProgress:(double)progress {}
- (void)showReadyToInstallAndRelaunch:(void (^)(SPUUserUpdateChoice))reply {
    [self status:@"Устанавливаем и перезапускаем…"];
    reply(self.requested ? SPUUserUpdateChoiceInstall : SPUUserUpdateChoiceDismiss);
}
- (void)showInstallingUpdateWithApplicationTerminated:(BOOL)terminated retryTerminatingApplication:(void (^)(void))retry {}
- (void)showUpdateInstalledAndRelaunched:(BOOL)relaunched acknowledgement:(void (^)(void))ack { ack(); }
- (void)dismissUpdateInstallation { [self.window orderOut:nil]; self.requested = NO; }
@end
void InstallHomeUpdate(void) {
    static HomeUpdateDriver *driver;
    if (!driver) {
        driver = [HomeUpdateDriver new];
        driver.engine = [[SPUUpdater alloc] initWithHostBundle:NSBundle.mainBundle applicationBundle:NSBundle.mainBundle userDriver:driver delegate:nil];
        NSError *error = nil;
        if (![driver.engine startUpdater:&error]) {
            [[NSAlert alertWithError:error] runModal];
            driver = nil;
            return;
        }
    }
    if (!driver.requested) {
        driver.requested = YES;
        [driver.engine checkForUpdates];
    }
}
