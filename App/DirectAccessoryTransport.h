#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Direct accessory transport. All methods and callbacks run on the main queue.
@interface DirectAccessoryTransport : NSObject
@property(nonatomic, copy, nullable) void (^onData)(NSData *data);
@property(nonatomic, readonly) BOOL active;
- (BOOL)startWithIdentifier:(NSString *)identifier transportType:(NSUInteger)transportType error:(NSError **)error;
- (BOOL)sendData:(NSData *)data error:(NSError **)error;
/// Notify CarKit that the hosted CarPlay session has stopped. This uses the iOS 18
/// private CARSessionRequestClient API and does not remove the paired vehicle record.
+ (BOOL)notifyCarPlaySessionStoppedWithHostIdentifier:(NSString *)identifier error:(NSError **)error
    NS_SWIFT_NAME(notifyCarPlaySessionStopped(hostIdentifier:));
- (void)stop;
@end
NS_ASSUME_NONNULL_END
