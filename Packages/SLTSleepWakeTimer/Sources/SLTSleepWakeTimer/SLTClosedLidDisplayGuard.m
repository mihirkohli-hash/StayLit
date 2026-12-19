//
//  SLTClosedLidDisplayGuard.m
//  StayLit
//
//  Created by Mihir Kohli on 2026.
//

#import <SLTSleepWakeTimer/SLTClosedLidDisplayGuard.h>
#import <SLTApplicationSupport/SLTApplicationSupport.h>
#import <SLTCommon/SLTCommon.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/pwr_mgt/IOPM.h>
#import "SLTClosedLidDisplayGuard+Private.h"

@interface SLTClosedLidDisplayGuard ()
@property (nonatomic, readwrite, getter = isRunning) BOOL running;
@property (nonatomic, nullable) CFRunLoopSourceRef powerSourceRunLoopSource;
@property (nonatomic, nullable) IONotificationPortRef lidNotificationPort;
@property (nonatomic) io_object_t lidNotification;
@property (nonatomic, copy, nullable) NSString *powerSourceType;
// Checks from an earlier start or charger change carry an older value and do nothing.
@property (nonatomic) NSUInteger checkGeneration;
@property (nonatomic) os_log_t log;
@end

static NSString * _Nullable SLTCurrentPowerSourceType(void)
{
    // A "Get" function: the caller does not own the string.
    Auto type = IOPSGetProvidingPowerSourceType(NULL);
    return type ? [(__bridge NSString *)type copy] : nil;
}

static void SLTPowerSourceDidChange(void *context)
{
    Auto displayGuard = (__bridge SLTClosedLidDisplayGuard *)context;
    [displayGuard powerSourceDidChangeToType:SLTCurrentPowerSourceType()];
}

static void SLTRootDomainDidSendMessage(void *context, io_service_t service, uint32_t messageType, void *messageArgument)
{
    if(messageType != kIOPMMessageClamshellStateChange)
    {
        return;
    }
    Auto displayGuard = (__bridge SLTClosedLidDisplayGuard *)context;
    [displayGuard lidDidChangeToClosed:(((uintptr_t)messageArgument & kClamshellStateBit) != 0)];
}

@implementation SLTClosedLidDisplayGuard

- (instancetype)init
{
    self = [super init];
    if(self)
    {
        _lidClosedProvider = ^BOOL { return SLTClosedLidDisplayGuard.isLidClosed; };
        _externalDisplayCountProvider = ^NSUInteger { return SLTDisplayParametersGetNumberOfExternalDisplays(); };
        _turnDisplayOff = ^{
            // displaysleepnow needs no root. It turns the display off, not the Mac.
            Auto task = [NSTask new];
            task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/pmset"];
            task.arguments = @[@"displaysleepnow"];
            task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
            task.standardError = NSFileHandle.fileHandleWithNullDevice;
            [task launchAndReturnError:nil];
        };
        // The display can light up a moment after the event, so a second, later check catches that.
        _checkDelays = @[@2, @6];
        _log = SLTLogCreateWithCategory("ClosedLidDisplayGuard");
    }
    return self;
}

- (void)dealloc
{
    [self stop];
}

+ (BOOL)isLidClosed
{
    io_service_t rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if(rootDomain == IO_OBJECT_NULL)
    {
        return NO;
    }
    id state = (__bridge_transfer id)IORegistryEntryCreateCFProperty(rootDomain, CFSTR("AppleClamshellState"), kCFAllocatorDefault, 0);
    IOObjectRelease(rootDomain);
    return [state isKindOfClass:NSNumber.class] && [state boolValue];
}

+ (BOOL)shouldTurnDisplayOffWithLidClosed:(BOOL)lidClosed numberOfExternalDisplays:(NSUInteger)numberOfExternalDisplays
{
    return lidClosed && numberOfExternalDisplays == 0;
}

- (void)start
{
    if(self.running)
    {
        return;
    }
    self.running = YES;
    self.checkGeneration += 1;
    self.powerSourceType = SLTCurrentPowerSourceType();

    // The context is not retained. stop removes the source before the guard goes away.
    Auto source = IOPSNotificationCreateRunLoopSource(SLTPowerSourceDidChange, (__bridge void *)self);
    if(source != NULL)
    {
        CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        self.powerSourceRunLoopSource = source;
    }

    // With SleepDisabled on, macOS may leave the built-in display on after the lid closes.
    IONotificationPortRef port = IONotificationPortCreate(kIOMainPortDefault);
    io_service_t rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if(port != NULL && rootDomain != IO_OBJECT_NULL)
    {
        IONotificationPortSetDispatchQueue(port, dispatch_get_main_queue());
        io_object_t notification = IO_OBJECT_NULL;
        if(IOServiceAddInterestNotification(port, rootDomain, kIOGeneralInterest, SLTRootDomainDidSendMessage,
                                            (__bridge void *)self, &notification) == KERN_SUCCESS)
        {
            self.lidNotificationPort = port;
            self.lidNotification = notification;
            port = NULL;
        }
    }
    if(rootDomain != IO_OBJECT_NULL) { IOObjectRelease(rootDomain); }
    if(port != NULL) { IONotificationPortDestroy(port); }
}

- (void)stop
{
    if(!self.running)
    {
        return;
    }
    self.running = NO;
    self.checkGeneration += 1;

    Auto source = self.powerSourceRunLoopSource;
    if(source != NULL)
    {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CFRelease(source);
        self.powerSourceRunLoopSource = NULL;
    }

    if(self.lidNotification != IO_OBJECT_NULL)
    {
        IOObjectRelease(self.lidNotification);
        self.lidNotification = IO_OBJECT_NULL;
    }
    if(self.lidNotificationPort != NULL)
    {
        IONotificationPortDestroy(self.lidNotificationPort);
        self.lidNotificationPort = NULL;
    }
}

- (void)powerSourceDidChangeToType:(NSString *)powerSourceType
{
    // The notification also fires for each change of the battery level.
    if(!self.running || [powerSourceType isEqualToString:self.powerSourceType] || (powerSourceType == nil && self.powerSourceType == nil))
    {
        return;
    }
    self.powerSourceType = powerSourceType;
    os_log(self.log, "The power source changed to %{public}@.", powerSourceType);
    [self scheduleChecks];
}

- (void)lidDidChangeToClosed:(BOOL)closed
{
    // An opened lid needs no action. A pending check reads the lid again and skips.
    if(!self.running || !closed)
    {
        return;
    }
    os_log(self.log, "The lid closed.");
    [self scheduleChecks];
}

- (void)scheduleChecks
{
    self.checkGeneration += 1;
    Auto generation = self.checkGeneration;
    AutoWeak weakSelf = self;
    for(NSNumber *delay in self.checkDelays)
    {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf turnDisplayOffIfNeededForGeneration:generation];
        });
    }
}

- (void)turnDisplayOffIfNeededForGeneration:(NSUInteger)generation
{
    if(!self.running || generation != self.checkGeneration)
    {
        return;
    }
    // The lid is read again here, so a lid the user opened in the meantime keeps its display.
    if([SLTClosedLidDisplayGuard shouldTurnDisplayOffWithLidClosed:self.lidClosedProvider()
                                           numberOfExternalDisplays:self.externalDisplayCountProvider()])
    {
        os_log(self.log, "Turning the display off, because the lid is closed.");
        self.turnDisplayOff();
    }
}

@end
