#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Swift, Objective-C istisnalarını (NSException) yakalayamaz. Bazı sistem
/// API'leri (ör. AVAudioEngine) hatayı istisnayla bildirir ve yakalanmazsa
/// uygulama kapanır. Bu yardımcı bloğu çalıştırır, istisnayı hataya çevirir.
@interface BeaconObjC : NSObject
+ (nullable NSError *)catching:(NS_NOESCAPE void (^)(void))block;
@end

NS_ASSUME_NONNULL_END
