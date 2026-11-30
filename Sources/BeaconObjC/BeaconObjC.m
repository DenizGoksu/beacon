#import "BeaconObjC.h"

@implementation BeaconObjC

+ (NSError *)catching:(NS_NOESCAPE void (^)(void))block {
    @try {
        block();
        return nil;
    } @catch (NSException *exception) {
        NSString *reason = exception.reason ?: exception.name;
        return [NSError errorWithDomain:@"dev.denizgoksu.Beacon.exception" code:1
                               userInfo:@{NSLocalizedDescriptionKey: reason}];
    }
}

@end
