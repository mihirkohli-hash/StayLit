//
//  SLTUserDefaultsSetting.m
//  StayLit
//

#import "SLTUserDefaultsSetting.h"

@interface SLTUserDefaultsSetting ()
@property (copy, nonatomic, readwrite) NSString *title;
@property (copy, nonatomic, readwrite) NSString *key;
@end

@implementation SLTUserDefaultsSetting

- (instancetype)initWithTitle:(NSString *)title key:(NSString *)key
{
    NSParameterAssert(title);
    NSParameterAssert(key);
    
    self = [super init];
    if(self)
    {
        self.title = title;
        self.key = key;
    }
    return self;
}

#pragma mark - Value

- (BOOL)value
{
    return [NSUserDefaults.standardUserDefaults boolForKey:self.key];
}

- (void)setValue:(BOOL)value
{
    [self willChangeValueForKey:@"value"];
    // Store NO, not a missing key: a missing key falls back to the registered default,
    // so a setting that defaults to on would tick itself again.
    [NSUserDefaults.standardUserDefaults setBool:value forKey:self.key];
    [self didChangeValueForKey:@"value"];
    
    [NSUserDefaults.standardUserDefaults synchronize];
}

#pragma mark - Reset

- (void)reset
{
    [NSUserDefaults.standardUserDefaults removeObjectForKey:self.key];
}

@end
