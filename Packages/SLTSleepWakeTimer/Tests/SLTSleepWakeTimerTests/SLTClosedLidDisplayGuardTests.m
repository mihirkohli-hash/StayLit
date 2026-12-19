//
//  SLTClosedLidDisplayGuardTests.m
//  SLTSleepWakeTimer
//
//  Created by Mihir Kohli on 2026.
//

#import <XCTest/XCTest.h>
#import <SLTCommon/SLTCommon.h>
#import <SLTSleepWakeTimer/SLTSleepWakeTimer.h>
#import "../../Sources/SLTSleepWakeTimer/SLTClosedLidDisplayGuard+Private.h"

// No real power source reports this type, so the first report always counts as a change.
static NSString * const SLTTestPowerSourceA = @"Test Power A";
static NSString * const SLTTestPowerSourceB = @"Test Power B";

@interface SLTClosedLidDisplayGuardTests : XCTestCase
@property (nonatomic) SLTClosedLidDisplayGuard *displayGuard;
@property (nonatomic) BOOL lidClosed;
@property (nonatomic) NSUInteger externalDisplays;
@property (nonatomic) NSUInteger displayOffCount;
@end

@implementation SLTClosedLidDisplayGuardTests

- (void)setUp
{
    [super setUp];
    self.lidClosed = YES;
    self.externalDisplays = 0;
    self.displayOffCount = 0;

    Auto displayGuard = [SLTClosedLidDisplayGuard new];
    AutoWeak weakSelf = self;
    displayGuard.lidClosedProvider = ^BOOL { return weakSelf.lidClosed; };
    displayGuard.externalDisplayCountProvider = ^NSUInteger { return weakSelf.externalDisplays; };
    displayGuard.turnDisplayOff = ^{ weakSelf.displayOffCount += 1; };
    displayGuard.checkDelays = @[@0];
    self.displayGuard = displayGuard;
}

- (void)tearDown
{
    [self.displayGuard stop];
    self.displayGuard = nil;
    [super tearDown];
}

- (void)waitForMainQueue:(NSTimeInterval)seconds
{
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

#pragma mark - Decision

- (void)testTurnsDisplayOffOnlyWithLidClosedAndNoExternalDisplay
{
    XCTAssertTrue([SLTClosedLidDisplayGuard shouldTurnDisplayOffWithLidClosed:YES numberOfExternalDisplays:0]);
    XCTAssertFalse([SLTClosedLidDisplayGuard shouldTurnDisplayOffWithLidClosed:YES numberOfExternalDisplays:1]);
    XCTAssertFalse([SLTClosedLidDisplayGuard shouldTurnDisplayOffWithLidClosed:NO numberOfExternalDisplays:0]);
    XCTAssertFalse([SLTClosedLidDisplayGuard shouldTurnDisplayOffWithLidClosed:NO numberOfExternalDisplays:2]);
}

#pragma mark - Charger changes

- (void)testChargerChangeWithLidClosedTurnsDisplayOff
{
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 1u);
}

- (void)testEachDelayChecksOnce
{
    self.displayGuard.checkDelays = @[@0, @0.1];
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.4];
    XCTAssertEqual(self.displayOffCount, 2u);
}

// The notification also fires when only the battery level changes.
- (void)testSamePowerSourceAgainDoesNothing
{
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 1u);
}

- (void)testPluggingInAndOutChecksEachTime
{
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceB];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 2u);
}

// A user who opens the lid before the check keeps the display on.
- (void)testLidOpenedBeforeTheCheckKeepsDisplayOn
{
    self.displayGuard.checkDelays = @[@0.2];
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    self.lidClosed = NO;
    [self waitForMainQueue:0.5];
    XCTAssertEqual(self.displayOffCount, 0u);
}

// With the lid closed, an external display is the one the user works on.
- (void)testExternalDisplayKeepsDisplayOn
{
    self.externalDisplays = 1;
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 0u);
}

- (void)testChargerChangeBeforeStartDoesNothing
{
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 0u);
}

// After the session ends, a pending check must not turn off a display the user now uses.
- (void)testStopCancelsPendingChecks
{
    self.displayGuard.checkDelays = @[@0.2];
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self.displayGuard stop];
    [self waitForMainQueue:0.5];
    XCTAssertEqual(self.displayOffCount, 0u);
    XCTAssertFalse(self.displayGuard.isRunning);
}

// A quick plug in and out schedules a new set of checks, so the older set must not run too.
- (void)testNewerChargerChangeReplacesPendingChecks
{
    self.displayGuard.checkDelays = @[@0.2];
    [self.displayGuard start];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceA];
    [self.displayGuard powerSourceDidChangeToType:SLTTestPowerSourceB];
    [self waitForMainQueue:0.5];
    XCTAssertEqual(self.displayOffCount, 1u);
}

#pragma mark - Lid changes

- (void)testClosingTheLidTurnsDisplayOff
{
    [self.displayGuard start];
    [self.displayGuard lidDidChangeToClosed:YES];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 1u);
}

- (void)testOpeningTheLidDoesNothing
{
    self.lidClosed = NO;
    [self.displayGuard start];
    [self.displayGuard lidDidChangeToClosed:NO];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 0u);
}

- (void)testLidCloseBeforeStartDoesNothing
{
    [self.displayGuard lidDidChangeToClosed:YES];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 0u);
}

// In clamshell mode with a monitor, the user works on the monitor.
- (void)testLidCloseWithExternalDisplayKeepsDisplayOn
{
    self.externalDisplays = 1;
    [self.displayGuard start];
    [self.displayGuard lidDidChangeToClosed:YES];
    [self waitForMainQueue:0.2];
    XCTAssertEqual(self.displayOffCount, 0u);
}

- (void)testStartAndStopTwiceIsSafe
{
    [self.displayGuard start];
    [self.displayGuard start];
    XCTAssertTrue(self.displayGuard.isRunning);
    [self.displayGuard stop];
    [self.displayGuard stop];
    XCTAssertFalse(self.displayGuard.isRunning);
}

@end
