// The one place SwiftDexPresenter reaches into Xcode's private simulator
// frameworks, CoreSimulator and SimulatorKit. Nothing here is public API: it
// follows what Xcode's own Simulator app does, as idb (meta/idb) does, and may
// need following again when Xcode changes. Every call that touches
// CoreSimulator blocks on another process, and answers on the main queue, so
// none may be made from the main thread.

#import <Foundation/Foundation.h>
#import <IOSurface/IOSurface.h>

NS_ASSUME_NONNULL_BEGIN

/// The domain of the errors the bridge reports.
extern NSErrorDomain const SDXSimulatorErrorDomain;

/// A simulated device that is running.
NS_SWIFT_SENDABLE
@interface SDXSimulatorDevice : NSObject

/// The device's identifier, as `simctl` lists it.
@property (readonly, copy) NSString *udid;

/// The name it was given, such as "iPhone 18 Pro".
@property (readonly, copy) NSString *name;

/// The system it runs, such as "iOS 27.3".
@property (readonly, copy) NSString *runtimeName;

/// The devices that are booted, in the default device set. Blocks.
+ (nullable NSArray<SDXSimulatorDevice *> *)bootedDevicesWithError:(NSError **)error
    NS_SWIFT_NAME(bootedDevices());

- (instancetype)init NS_UNAVAILABLE;

@end

/// The main screen of a booted device, as the IOSurface the device draws into.
///
/// The surface is the screen masked to its shape: its corners are clear, and
/// the Dynamic Island, where a device has one, is drawn in it.
NS_SWIFT_SENDABLE
@interface SDXSimulatorScreen : NSObject

/// Finds the main screen of the booted device with the given identifier.
/// Blocks.
+ (nullable instancetype)screenOfDeviceWithUDID:(NSString *)udid error:(NSError **)error
    NS_SWIFT_NAME(init(deviceUDID:));

/// The screen as it is now, or `nil` while the device has none.
@property (readonly, nullable) IOSurfaceRef surface;

/// The radius of the screen's corners, as a fraction of its width, read from
/// where the mask turns the surface clear. 0 for a screen with square corners.
@property (readonly) CGFloat cornerRadiusFraction;

/// Starts telling of changes to the screen, on the given queue: `damaged`
/// when the device has drawn into the surface, `surfaceChanged` when it has
/// put a new surface in its place. Blocks.
- (void)startOnQueue:(dispatch_queue_t)queue
      surfaceChanged:(void (NS_SWIFT_SENDABLE ^)(IOSurfaceRef _Nullable surface))surfaceChanged
             damaged:(void (NS_SWIFT_SENDABLE ^)(void))damaged;

/// Stops telling of changes. Blocks.
- (void)stop;

- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END
