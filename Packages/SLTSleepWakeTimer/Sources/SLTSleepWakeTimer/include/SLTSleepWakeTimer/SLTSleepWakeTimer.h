//
//  SLTSleepWakeTimer.h
//  StayLit
//

#import <Foundation/Foundation.h>
#import <SLTApplicationSupport/SLTApplicationSupport.h>
#import <SLTCommon/SLTExport.h>
#import <SLTSleepWakeTimer/SLTClosedLidSleepGuard.h>
#import <SLTSleepWakeTimer/SLTClosedLidDisplayGuard.h>

NS_ASSUME_NONNULL_BEGIN

SLT_EXPORT NSTimeInterval const SLTSleepWakeTimeIntervalIndefinite;

typedef void (^SLTSleepWakeTimerCompletionBlock)(BOOL cancelled);

@protocol SLTSleepWakeTimerDelegate;

@interface SLTSleepWakeTimer : NSObject

/// An optional delegate.
@property (weak, nonatomic, nullable) id<SLTSleepWakeTimerDelegate> delegate;

/// Returns the completion date for the currently scheduled timer.
///
/// If the timer was scheduled for 0 seconds (Infinity), the fireDate is nil.
@property (copy, nonatomic, readonly, nullable) NSDate *fireDate;

/// The initial time interval that was set to schedule the timer.
@property (nonatomic, readonly) NSTimeInterval scheduledTimeInterval;

/// Returns YES if a task is scheduled and running.
@property (readonly, nonatomic, getter=isScheduled) BOOL scheduled;

/// An optional completion block when the task finishes at the fireDate
/// or when invalidate is called manually.
@property (copy, nonatomic, nullable) SLTSleepWakeTimerCompletionBlock completionBlock;

/// Schedule the Caffeinate Task for a given amount of seconds.
/// The optional completion block will be called after the interval.
/// If you pass 0 seconds, the task will be scheduled without a fireDate.
/// After invocation, the fireDate property is set.
/// @param timeInterval A time interval in seconds
/// @param completion An optional completion block
- (void)scheduleWithTimeInterval:(NSTimeInterval)timeInterval
                      completion:(nullable SLTSleepWakeTimerCompletionBlock)completion;

/// Invalidates the timer, cancels the Caffeinate Task and resets
/// the fireDate to nil.
- (void)invalidate;

/// Restarts the running session so it uses the current sleep settings.
///
/// The fire date and the scheduled time interval stay the same, and no
/// deactivate callback fires. Does nothing if the timer is not scheduled.
- (void)reapplySettings;

@end

@protocol SLTSleepWakeTimerDelegate <NSObject>
@optional
/// The sleep wake timer will activate with the provided time interval.
/// @param sleepWakeTimer The delegating sleep wake timer
/// @param timeInterval A time interval
- (void)sleepWakeTimer:(SLTSleepWakeTimer *)sleepWakeTimer willActivateWithTimeInterval:(NSTimeInterval)timeInterval;

/// The sleep wake timer did deactivate.
/// @param sleepWakeTimer The delegating sleep wake timer
- (void)sleepWakeTimerDidDeactivate:(SLTSleepWakeTimer *)sleepWakeTimer;

/// The lid-close setting is on, but `SleepDisabled` could not be turned on.
/// The session still runs, and only `caffeinate -s` keeps a closed lid awake.
/// Not called in a sandboxed build, which cannot use `SleepDisabled` at all.
/// @param sleepWakeTimer The delegating sleep wake timer
- (void)sleepWakeTimerCouldNotKeepAwakeWithLidClosed:(SLTSleepWakeTimer *)sleepWakeTimer;
@end

NS_ASSUME_NONNULL_END
