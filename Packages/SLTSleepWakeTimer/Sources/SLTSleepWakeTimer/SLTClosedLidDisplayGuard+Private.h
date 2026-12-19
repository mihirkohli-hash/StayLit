//
//  SLTClosedLidDisplayGuard+Private.h
//  StayLit
//
//  Created by Mihir Kohli on 2026.
//

#import <SLTSleepWakeTimer/SLTClosedLidDisplayGuard.h>

NS_ASSUME_NONNULL_BEGIN

@interface SLTClosedLidDisplayGuard ()

/// Returns YES if the built-in display should be turned off.
+ (BOOL)shouldTurnDisplayOffWithLidClosed:(BOOL)lidClosed numberOfExternalDisplays:(NSUInteger)numberOfExternalDisplays;

/// Tells the guard which power source now provides power, for example `AC Power`.
/// Only a change of the source schedules the checks. The battery level alone does not.
- (void)powerSourceDidChangeToType:(nullable NSString *)powerSourceType;

/// Tells the guard that the lid closed or opened. Closing schedules the checks.
- (void)lidDidChangeToClosed:(BOOL)closed;

/// Tests replace these to avoid real hardware and to observe the result.
@property (nonatomic, copy) BOOL (^lidClosedProvider)(void);
@property (nonatomic, copy) NSUInteger (^externalDisplayCountProvider)(void);
@property (nonatomic, copy) void (^turnDisplayOff)(void);

/// Seconds after a charger change or a lid close at which the guard checks the display.
@property (nonatomic, copy) NSArray<NSNumber *> *checkDelays;

@end

NS_ASSUME_NONNULL_END
