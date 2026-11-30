/// Sistem çerçevelerinin (XPC, EventKit, AVFoundation, Speech, QuickLook…)
/// herhangi bir iş parçacığından çağırdığı geri çağrıları ana aktörden ayırır.
///
/// Neden: Beacon'da varsayılan yalıtım ana aktördür. Bu çerçevelerin çoğu geri
/// çağrı parametrelerini `@Sendable` olarak bildirmez; o zaman Swift kapanışı ana
/// aktöre ait sayar ve arka planda çağrılınca uygulamayı bilerek çökertir.
/// `offMain { … }` kapanışı `@Sendable` yapar: içinde ana aktör durumuna doğrudan
/// dokunmak derleme hatası olur, iş `DispatchQueue.main.async` ile geri taşınmalıdır.
nonisolated func offMain<each T, R>(_ body: @escaping @Sendable (repeat each T) -> R) -> @Sendable (repeat each T) -> R {
    body
}
