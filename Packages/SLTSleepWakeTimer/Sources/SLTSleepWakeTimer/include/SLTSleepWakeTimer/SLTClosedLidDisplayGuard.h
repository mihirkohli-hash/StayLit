//
//  SLTClosedLidDisplayGuard.h
//  StayLit
//
//  Created by Mihir Kohli on 2026.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Keeps the built-in display dark while the lid is closed.
///
/// With `SleepDisabled` on, a closed Mac stays awake. Connecting or removing the charger
/// then can light up the built-in display behind the closed lid, and the display stays
/// on while the session holds it awake. The guard turns the display off again after a
/// charger change or a lid close.
/// It does nothing while an external display is connected, because the user works on it.
@interface SLTClosedLidDisplayGuard : NSObject

/// Returns YES if the lid of the Mac is closed.
@property (class, nonatomic, readonly) BOOL isLidClosed;

/// Starts to watch for charger changes and lid closes. Calling it again has no effect.
- (void)start;

/// Stops watching and cancels checks that have not run yet.
- (void)stop;

@property (nonatomic, readonly, getter = isRunning) BOOL running;

@end

NS_ASSUME_NONNULL_END
