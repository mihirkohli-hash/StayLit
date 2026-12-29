//
//  SLTAppController.m
//  StayLit
//

#import "SLTAppController.h"
#import <SLTCommon/SLTCommon.h>
#import "SLTLocalizedStrings.h"
#import "SLTMainMenu.h"
#import "SLTBatteryCapacityThreshold.h"
#import "SLTActivationDurationsMenuController.h"
#import "SLTActivationUserNotification.h"

// Deprecated!
#define SLT_MINUTES(m) (m * 60.0f)
#define SLT_HOURS(h) (h * 3600.0f)

@interface SLTAppController () <SLTStatusItemControllerDataSource, SLTStatusItemControllerDelegate, SLTActivationDurationsMenuControllerDelegate, SLTSleepWakeTimerDelegate>
@property (nonatomic, readwrite) SLTSleepWakeTimer *sleepWakeTimer;
@property (nonatomic) BOOL didOfferClosedLidPermission;
@property (nonatomic) BOOL didWarnClosedLidUnavailable;
@property (nonatomic) BOOL keepAwakeOnLidCloseEnabled;
@property (nonatomic, readwrite) SLTStatusItemController *statusItemController;
@property (nonatomic) SLTActivationDurationsMenuController *menuController;

@property (nonatomic) NSTimeInterval workspaceScheduledTimeInterval;

// Menu
@property (nonatomic) NSMenu *menu;
@end

@implementation SLTAppController

#pragma mark - Life Cycle

- (instancetype)init
{
    self = [super init];
    if(self)
    {
        // The Settings drop-down binds to this key. Without a registered value it would
        // show no selection until the user picks one.
        [NSUserDefaults.standardUserDefaults registerDefaults:@{
            SLTUserDefaultsKeyMenuBarIconColor: @(SLTMenuBarIconColorWhite),
            SLTUserDefaultsKeyMenuBarIconPulseDurationMilliseconds: @((NSInteger)(SLTDefaultMenuBarIconPulseDuration * 1000)),
            // The pulse costs about 9 % CPU for as long as a session runs, so users turn it on themselves.
            SLTUserDefaultsKeyMenuBarIconPulseDisabled: @YES,
            // A closed Mac in a bag can overheat, so the thermal cut-off is on unless the user turns it off.
            SLTUserDefaultsKeyThermalStateMonitoringEnabled: @YES,
            SLTUserDefaultsKeyThermalStateThreshold: @(NSProcessInfoThermalStateSerious),
            // A missing value must stay 10 %, the level that users who never picked one
            // had before the minimum became 5 %.
            SLTUserDefaultsKeyBatteryCapacityThreshold: @10
        }];

        // Zero means an indefinite timer, so "nothing to restore" needs a negative value.
        self.workspaceScheduledTimeInterval = -1;

        [self configureStatusItemController];
        [self configureSleepWakeTimer];
        [self configureEventHandler];
        [self configureUserNotificationCenter];
        [self configureMainMenu];

        Auto center = NSNotificationCenter.defaultCenter;
        [center addObserver:self
                   selector:@selector(applicationWillFinishLaunching:)
                       name:NSApplicationWillFinishLaunchingNotification
                     object:nil];
        [center addObserver:self
                   selector:@selector(applicationDidChangeScreenParameters:)
                       name:NSApplicationDidChangeScreenParametersNotification
                     object:nil];
        [center addObserver:self
                   selector:@selector(batteryCapacityThresholdDidChange:)
                       name:kSLTBatteryCapacityThresholdDidChangeNotification
                     object:nil];

        // The defaults key has dots in it, which KVO reads as a key path. So the
        // controller compares the setting on every defaults change instead.
        self.keepAwakeOnLidCloseEnabled = [NSUserDefaults.standardUserDefaults slt_isKeepAwakeOnLidCloseEnabled];
        [center addObserver:self
                   selector:@selector(userDefaultsDidChange:)
                       name:NSUserDefaultsDidChangeNotification
                     object:NSUserDefaults.standardUserDefaults];
        [center addObserver:self
                   selector:@selector(thermalStateDidChange:)
                       name:NSProcessInfoThermalStateDidChangeNotification
                     object:nil];
        
        [self registerForWorkspaceSessionNotifications];
    }
    return self;
}

- (void)dealloc
{
    Auto center = NSNotificationCenter.defaultCenter;
    [center removeObserver:self name:NSApplicationDidFinishLaunchingNotification object:nil];
    [center removeObserver:self name:NSApplicationDidChangeScreenParametersNotification object:nil];
    [center removeObserver:self name:kSLTBatteryCapacityThresholdDidChangeNotification object:nil];
    [center removeObserver:self name:NSUserDefaultsDidChangeNotification object:nil];
    [center removeObserver:self name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    
    [self unregisterFromWorkspaceSessionNotifications];
}

#pragma mark - Main Menu

- (void)configureMainMenu
{
    Auto menuController = [SLTActivationDurationsMenuController new];
    menuController.delegate = self;
    self.menuController = menuController;
    
    self.menu = SLTCreateMainMenuWithActivationDurationsSubMenu(menuController.menu);
}

#pragma mark - Status Item Controller

- (void)configureStatusItemController
{
    Auto statusItemController = [SLTStatusItemController new];
    statusItemController.dataSource = self;
    statusItemController.delegate = self;
    self.statusItemController = statusItemController;
}

#pragma mark - Sleep Wake Timer

- (void)configureSleepWakeTimer
{
    Auto sleepWakeTimer = [SLTSleepWakeTimer new];
    sleepWakeTimer.delegate = self;
    self.sleepWakeTimer = sleepWakeTimer;

    [SLTClosedLidSleepGuard resetIfLeftEnabledByPreviousRun];
    
    // Activate on launch if needed
    if([NSUserDefaults.standardUserDefaults slt_isActivatedOnLaunch])
    {
        [self activateTimer];
    }
}

- (void)activateTimer
{
    [self activateTimerWithTimeInterval:self.defaultTimeInterval];
}

- (void)activateTimerWithTimeInterval:(NSTimeInterval)timeInterval
{
    // Do not allow negative time intervals
    if(timeInterval < 0)
    {
        return;
    }

    // Starting while the Mac is already too hot or too low on battery would end at once,
    // or keep a closed Mac awake in exactly the state the user asked to avoid.
    Auto cutoffReason = [self cutoffReason];
    if(cutoffReason != nil)
    {
        [self postCutoffNotificationWithReason:cutoffReason];
        return;
    }

    Auto defaults = NSUserDefaults.standardUserDefaults;
    
    Auto timerCompletion = ^(BOOL cancelled) {
        // Post deactivation notification
        Auto notification = [[SLTActivationUserNotification alloc] initWithFireDate:nil activating:NO];
        [SLTUserNotificationCenter.sharedCenter postNotification:notification];

        // Quit on timer expiration
        if(cancelled == NO && [defaults slt_isQuitOnTimerExpirationEnabled])
        {
            [NSApplication.sharedApplication terminate:nil];
        }
    };
    [self offerClosedLidPermissionIfNeeded];
    [self.sleepWakeTimer scheduleWithTimeInterval:timeInterval completion:timerCompletion];

    // Post activation notification
    Auto fireDate = self.sleepWakeTimer.fireDate;
    Auto notification = [[SLTActivationUserNotification alloc] initWithFireDate:fireDate activating:YES];
    [SLTUserNotificationCenter.sharedCenter postNotification:notification];
}

// Keeping a closed lid awake needs a one-time administrator permission, also on power.
// On power, caffeinate -s only helps with an external display connected. The offer
// appears once per launch.
- (void)offerClosedLidPermissionIfNeeded
{
    if(![NSUserDefaults.standardUserDefaults slt_isKeepAwakeOnLidCloseEnabled]
       || self.didOfferClosedLidPermission
       || !SLTClosedLidSleepGuard.isSupported
       || SLTClosedLidSleepGuard.isAuthorized)
    {
        return;
    }
    self.didOfferClosedLidPermission = YES;

    Auto alert = [NSAlert new];
    alert.messageText = SLT_L10N_LID_PERMISSION_TITLE;
    alert.informativeText = SLT_L10N_LID_PERMISSION_BODY;
    [alert addButtonWithTitle:SLT_L10N_LID_PERMISSION_ALLOW];
    [alert addButtonWithTitle:SLT_L10N_LID_PERMISSION_NOT_NOW];
    if([alert runModal] != NSAlertFirstButtonReturn)
    {
        return;
    }

    NSError *error = nil;
    if(![SLTClosedLidSleepGuard installAuthorizationWithError:&error])
    {
        Auto failure = [NSAlert new];
        failure.messageText = SLT_L10N_LID_PERMISSION_FAILED_TITLE;
        failure.informativeText = error.localizedDescription;
        [failure runModal];
    }
}

- (void)terminateTimer
{
    if([self.sleepWakeTimer isScheduled])
    {
        [self.sleepWakeTimer invalidate];
    }
}

#pragma mark - Lid Close Setting Changes

// The caffeinate options and the SleepDisabled session are fixed when a session starts.
// A running session restarts, so the new setting takes effect at once.
- (void)userDefaultsDidChange:(NSNotification *)notification
{
    // The notification can arrive on any thread, and the timer state belongs to the main thread.
    AutoWeak weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        Auto strongSelf = weakSelf;

        // A stricter thermal setting must stop a Mac that is already that hot, without
        // waiting for the next thermal state change.
        [strongSelf deactivateIfLimitExceeded];

        Auto enabled = [NSUserDefaults.standardUserDefaults slt_isKeepAwakeOnLidCloseEnabled];
        if(strongSelf == nil || enabled == strongSelf.keepAwakeOnLidCloseEnabled)
        {
            return;
        }
        strongSelf.keepAwakeOnLidCloseEnabled = enabled;

        if(![strongSelf.sleepWakeTimer isScheduled])
        {
            return;
        }
        [strongSelf offerClosedLidPermissionIfNeeded];
        [strongSelf.sleepWakeTimer reapplySettings];
    });
}

#pragma mark - Default Time Interval

- (NSTimeInterval)defaultTimeInterval
{
    return NSUserDefaults.standardUserDefaults.slt_defaultTimeInterval;
}

#pragma mark - Activate on Launch

- (IBAction)toggleActivateOnLaunch:(id)sender
{
    Auto defaults = NSUserDefaults.standardUserDefaults;
    defaults.slt_activateOnLaunch = ![defaults slt_isActivatedOnLaunch];
    [defaults synchronize];
}

#pragma mark - User Notification Center

- (void)configureUserNotificationCenter
{
    Auto center = SLTUserNotificationCenter.sharedCenter;
    [center requestAuthorizationIfUndetermined];
    [center clearAllDeliveredNotifications];
}

#pragma mark - Battery and Thermal Cut-Off

// Returns why StayLit must not keep the Mac awake now, or nil when it may.
- (nullable NSString *)cutoffReason
{
    Auto defaults = NSUserDefaults.standardUserDefaults;
    Auto batteryMonitor = SLTDevice.currentDevice.batteryMonitor;
    Auto cutoff = [defaults slt_cutoffForThermalState:NSProcessInfo.processInfo.thermalState
                                            onBattery:batteryMonitor.state == SLTDeviceBatteryStateUnplugged
                                      batteryCapacity:batteryMonitor.currentCapacity];
    switch(cutoff)
    {
        case SLTCutoffThermal:
            return SLT_L10N_CUTOFF_THERMAL_BODY_TEXT;
        case SLTCutoffBattery:
            return SLT_L10N_CUTOFF_BATTERY_BODY_TEXT(defaults.slt_batteryCapacityThreshold);
        case SLTCutoffNone:
            return nil;
    }
}

- (void)deactivateIfLimitExceeded
{
    if(![self.sleepWakeTimer isScheduled])
    {
        return;
    }

    Auto reason = [self cutoffReason];
    if(reason == nil)
    {
        return;
    }

    [self terminateTimer];

    // terminateTimer posts the generic "Allowing Sleep" notification on the next main queue
    // turn. This one shares its identifier and comes after it, so it replaces it with the reason.
    AutoWeak weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf postCutoffNotificationWithReason:reason];
    });
}

- (void)postCutoffNotificationWithReason:(NSString *)reason
{
    Auto notification = [SLTUserNotification new];
    notification.identifier = SLTActivationUserNotificationIdentifier;
    [notification setLocalizedTitleWithKey:SLT_L10N_CUTOFF_TITLE arguments:nil];
    [notification setLocalizedBodyTextWithKey:reason arguments:nil];
    [SLTUserNotificationCenter.sharedCenter postNotification:notification];
}

// The notification arrives on any thread, and the timer state belongs to the main thread.
- (void)thermalStateDidChange:(NSNotification *)notification
{
    AutoWeak weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf deactivateIfLimitExceeded];
    });
}

#pragma mark - Device Power Monitoring

- (void)deviceParameterDidChange:(NSNotification *)notification
{
    NSParameterAssert(notification);
    
    Auto device = (SLTDevice *)notification.object;
    Auto defaults = NSUserDefaults.standardUserDefaults;
    
    Auto userInfo = notification.userInfo;
    Auto deviceParameter = (SLTDeviceParameter)userInfo[SLTDeviceParameterKey];
    if([deviceParameter isEqualToString:SLTDeviceParameterBattery])
    {
        if([defaults slt_isBatteryCapacityThresholdEnabled] == NO) { return; }

        [self deactivateIfLimitExceeded];
    }
    else if([deviceParameter isEqualToString:SLTDeviceParameterLowPowerMode])
    {
        if([defaults slt_isLowPowerModeMonitoringEnabled] == NO) { return; }
        
        if([device.lowPowerModeMonitor isLowPowerModeEnabled] && [self.sleepWakeTimer isScheduled])
        {
            [self terminateTimer];
        }
    }
}

- (void)enableDevicePowerMonitoring
{
    Auto device = SLTDevice.currentDevice;
    Auto center = NSNotificationCenter.defaultCenter;
    Auto defaults = NSUserDefaults.standardUserDefaults;
    
    [center addObserver:self
               selector:@selector(deviceParameterDidChange:)
                   name:SLTDeviceParameterDidChangeNotification
                 object:device];
    
    if([defaults slt_isBatteryCapacityThresholdEnabled])
    {
        device.batteryMonitoringEnabled = YES;
    }
    if([defaults slt_isLowPowerModeMonitoringEnabled])
    {
        device.lowPowerModeMonitoringEnabled = YES;
    }
}

- (void)disableDevicePowerMonitoring
{
    Auto device = SLTDevice.currentDevice;
    Auto center = NSNotificationCenter.defaultCenter;
    
    [center removeObserver:self
                      name:SLTDeviceParameterDidChangeNotification
                    object:device];
    
    device.batteryMonitoringEnabled = NO;
    device.lowPowerModeMonitoringEnabled = NO;
}

#pragma mark - Battery Capacity Threshold Changes

- (void)batteryCapacityThresholdDidChange:(NSNotification *)notification
{
    if([self.sleepWakeTimer isScheduled])
    {
        [self terminateTimer];
    }
}

#pragma mark - Workspace Session Handling

- (void)registerForWorkspaceSessionNotifications
{
    Auto workspaceCenter = NSWorkspace.sharedWorkspace.notificationCenter;
    [workspaceCenter addObserver:self
                        selector:@selector(workspaceSessionDidBecomeActive:)
                            name:NSWorkspaceSessionDidBecomeActiveNotification
                          object:nil];
    [workspaceCenter addObserver:self
                        selector:@selector(workspaceSessionDidResignActive:)
                            name:NSWorkspaceSessionDidResignActiveNotification
                          object:nil];
}

- (void)unregisterFromWorkspaceSessionNotifications
{
    Auto workspaceCenter = NSWorkspace.sharedWorkspace.notificationCenter;
    [workspaceCenter removeObserver:self
                               name:NSWorkspaceSessionDidBecomeActiveNotification
                             object:nil];
    [workspaceCenter removeObserver:self
                               name:NSWorkspaceSessionDidResignActiveNotification
                             object:nil];
}

- (void)workspaceSessionDidBecomeActive:(NSNotification *)notification
{
    Auto defaults = NSUserDefaults.standardUserDefaults;
    if([defaults slt_isDeactivateOnUserSwitchEnabled] && self.workspaceScheduledTimeInterval >= 0)
    {
        Auto interval = self.workspaceScheduledTimeInterval;
        self.workspaceScheduledTimeInterval = -1;
        if(![self.sleepWakeTimer isScheduled])
        {
            [self activateTimerWithTimeInterval:interval];
        }
    }
}

- (void)workspaceSessionDidResignActive:(NSNotification *)notification
{
    Auto defaults = NSUserDefaults.standardUserDefaults;
    if([defaults slt_isDeactivateOnUserSwitchEnabled] && [self.sleepWakeTimer isScheduled])
    {
        self.workspaceScheduledTimeInterval = self.sleepWakeTimer.scheduledTimeInterval;
        [self terminateTimer];
    }
}

#pragma mark - Event Handling

- (void)applicationWillFinishLaunching:(NSNotification *)notification
{
    [SLTEventHandler.defaultHandler registerAsDefaultEventHandler];
}

- (void)configureEventHandler
{
    Auto eventHandler = SLTEventHandler.defaultHandler;
    
    AutoWeak weakSelf = self;
    [eventHandler registerActionNamed:@"activate" block:^(SLTEvent *event) {
        [weakSelf handleActivateActionForEvent:event];
    }];
    
    [eventHandler registerActionNamed:@"deactivate" block:^(SLTEvent *event) {
        Auto strongSelf = weakSelf;
        [strongSelf terminateTimer];
        strongSelf.statusItemController.appearance = SLTStatusItemAppearanceInactive;
    }];
    
    [eventHandler registerActionNamed:@"toggle" block:^(SLTEvent *event) {
        Auto strongSelf = weakSelf;
        [strongSelf statusItemControllerShouldPerformPrimaryAction:strongSelf.statusItemController];
    }];
}

- (void)handleActivateActionForEvent:(SLTEvent *)event
{
    Auto parameters = event.arguments;
    NSString *seconds = parameters[@"seconds"];
    NSString *minutes = parameters[@"minutes"];
    NSString *hours = parameters[@"hours"];

    // Activate indefinitely if there are no parameters
    NSTimeInterval interval = SLTSleepWakeTimeIntervalIndefinite;
    if(seconds != nil)
    {
        interval = (NSTimeInterval)ceil(seconds.doubleValue);
    }
    else if(minutes != nil)
    {
        interval = (NSTimeInterval)SLT_MINUTES(ceil(minutes.doubleValue));
    }
    else if(hours != nil)
    {
        interval = (NSTimeInterval)SLT_HOURS(ceil(hours.doubleValue));
    }
    else if(parameters != nil && parameters.count > 0)
    {
        // Only unknown parameters. The request makes no sense, so it only stops the timer.
        interval = -1;
    }

    [self terminateTimer];

    // A negative or non-numeric duration is rejected. The icon then stays inactive.
    if(!isfinite(interval) || interval < 0)
    {
        return;
    }

    // terminateTimer reports the deactivation on the next main queue turn. Activating
    // right away would let that late report switch the new session's icon back to inactive.
    AutoWeak weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf activateTimerWithTimeInterval:interval];
    });
}

#pragma mark - Internal / External Screen Parameter Changes

- (void)applicationDidChangeScreenParameters:(NSNotification *)notification
{
    if([NSUserDefaults.standardUserDefaults slt_isActivateOnExternalDisplayConnectedEnabled] == NO)
    {
        return;
    }
    
    NSUInteger numberOfExternalScreens = SLTDisplayParametersGetNumberOfExternalDisplays();
    Auto sleepWakeTimer = self.sleepWakeTimer;
    
    if(numberOfExternalScreens == 0)
    {
        // Only the main screen is connected, deactivate!
        if([sleepWakeTimer isScheduled])
        {
            [self terminateTimer];
        }
    }
    else
    {
        // The main screen and at least one external screen, activate!
        if([sleepWakeTimer isScheduled] == NO)
        {
            [self activateTimer];
        }
    }
}

#pragma mark - SLTStatusItemControllerDataSource

- (NSMenu *)menuForStatusItemController:(SLTStatusItemController *)controller
{
    return self.menu;
}

#pragma mark - SLTStatusItemControllerDelegate

- (void)statusItemControllerShouldPerformPrimaryAction:(SLTStatusItemController *)controller
{
    if([self.sleepWakeTimer isScheduled])
    {
        [self terminateTimer];
    }
    else
    {
        [self activateTimer];
    }
}

#pragma mark - SLTActivationDurationsMenuControllerDelegate

- (SLTActivationDuration *)currentActivationDuration
{
    Auto sleepWakeTimer = self.sleepWakeTimer;
    if(![sleepWakeTimer isScheduled])
    {
        return nil;
    }

    NSTimeInterval seconds = sleepWakeTimer.scheduledTimeInterval;
    return [[SLTActivationDuration alloc] initWithSeconds:seconds];
}

- (void)activationDurationsMenuController:(SLTActivationDurationsMenuController *)controller didSelectActivationDuration:(SLTActivationDuration *)activationDuration
{
    [self terminateTimer];

    AutoWeak weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimeInterval seconds = activationDuration.seconds;
        [weakSelf activateTimerWithTimeInterval:seconds];
    });
}

- (NSDate *)fireDateForMenuController:(SLTActivationDurationsMenuController *)controller
{
    return self.sleepWakeTimer.fireDate;
}

#pragma mark - SLTSleepWakeTimerDelegate

- (void)sleepWakeTimer:(SLTSleepWakeTimer *)sleepWakeTimer willActivateWithTimeInterval:(NSTimeInterval)timeInterval
{
    // Update the status item
    self.statusItemController.appearance = SLTStatusItemAppearanceActive;
    
    [self enableDevicePowerMonitoring];
}

- (void)sleepWakeTimerDidDeactivate:(SLTSleepWakeTimer *)sleepWakeTimer
{
    // Update the status item
    self.statusItemController.appearance = SLTStatusItemAppearanceInactive;
    
    [self disableDevicePowerMonitoring];
}

// Without a notification the session looks active, and the user only finds out when the Mac
// sleeps under a closed lid. Once per launch is enough, because each activation would repeat it.
- (void)sleepWakeTimerCouldNotKeepAwakeWithLidClosed:(SLTSleepWakeTimer *)sleepWakeTimer
{
    // On power with an external display, caffeinate -s still keeps the closed Mac awake.
    Auto caffeinateCoversLid = !SLTClosedLidSleepGuard.isOnBatteryPower
                               && SLTDisplayParametersGetNumberOfExternalDisplays() > 0;
    if(self.didWarnClosedLidUnavailable || caffeinateCoversLid)
    {
        return;
    }
    self.didWarnClosedLidUnavailable = YES;
    // The notification tells the user to activate again for the permission prompt, so the next
    // activation must offer it again, even if the user chose "Not Now" earlier in this launch.
    self.didOfferClosedLidPermission = NO;

    Auto notification = [SLTUserNotification new];
    notification.identifier = @"SLTClosedLidUnavailableIdentifier";
    [notification setLocalizedTitleWithKey:SLT_L10N_LID_UNAVAILABLE_TITLE arguments:nil];
    [notification setLocalizedBodyTextWithKey:SLT_L10N_LID_UNAVAILABLE_BODY_TEXT arguments:nil];
    [SLTUserNotificationCenter.sharedCenter postNotification:notification];
}

@end
