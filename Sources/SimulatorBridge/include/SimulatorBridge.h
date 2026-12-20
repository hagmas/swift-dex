// The one place SwiftDexPresenter reaches into Xcode's private simulator
// frameworks, CoreSimulator and SimulatorKit. Nothing here is public API: it
// follows what Xcode's own Simulator app does, as idb (meta/idb) does, and may
// need following again when Xcode changes.
//
// Every call that touches CoreSimulator waits on another process: the device
// and its screen live in CoreSimulator's service, reached through proxies.
// Any thread may make them, the main thread included, and none was seen to
// stop it (2026-12, Xcode 27). Reading a screen's surface takes well under a
// millisecond; finding the devices or a screen takes up to a tenth of a
// second the first time, and waits on the service if it is busy, so those
// are best made on a queue of their own.

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOSurface/IOSurface.h>

NS_ASSUME_NONNULL_BEGIN

/// The domain of the errors the bridge reports.
extern NSErrorDomain const SDXSimulatorErrorDomain;

/// What kind of device a simulated one is.
typedef NS_ENUM(NSInteger, SDXDeviceFamily) {
    SDXDeviceFamilyPhone,
    SDXDeviceFamilyTablet,
} NS_SWIFT_NAME(SimulatorDeviceFamily);

/// A simulated device that is running.
NS_SWIFT_SENDABLE
@interface SDXSimulatorDevice : NSObject

/// The device's identifier, as `simctl` lists it.
@property (readonly, copy) NSString *udid;

/// The name it was given, such as "iPhone 18 Pro".
@property (readonly, copy) NSString *name;

/// The system it runs, such as "iOS 27.3".
@property (readonly, copy) NSString *runtimeName;

/// Whether it is an iPhone or an iPad.
@property (readonly) SDXDeviceFamily family;

/// The devices that are booted, in the default device set. Blocks.
+ (nullable NSArray<SDXSimulatorDevice *> *)bootedDevicesWithError:(NSError **)error
    NS_SWIFT_NAME(bootedDevices());

- (instancetype)init NS_UNAVAILABLE;

@end

/// Which way up a screen's interface is drawn, as UIKit's
/// `UIInterfaceOrientation` numbers it.
///
/// The surface a device draws into stays upright however the device is
/// turned: the interface is drawn turned in it.
typedef NS_ENUM(NSInteger, SDXScreenOrientation) {
    SDXScreenOrientationPortrait = 1,
    SDXScreenOrientationPortraitUpsideDown = 2,
    SDXScreenOrientationLandscapeRight = 3,
    SDXScreenOrientationLandscapeLeft = 4,
} NS_SWIFT_NAME(SimulatorScreenOrientation);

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

/// Which way up the interface is drawn in the surface now.
///
/// It is the interface's, not the device's: an app that takes no landscape
/// stays portrait however the device is turned.
@property (readonly) SDXScreenOrientation orientation;

/// Starts telling of changes to the screen, on the given queue: `damaged`
/// when the device has drawn into the surface, `surfaceChanged` when it has
/// put a new surface in its place, `orientationChanged` when the interface
/// may have turned.
- (void)startOnQueue:(dispatch_queue_t)queue
      surfaceChanged:(void (NS_SWIFT_SENDABLE ^)(IOSurfaceRef _Nullable surface))surfaceChanged
             damaged:(void (NS_SWIFT_SENDABLE ^)(void))damaged
  orientationChanged:(void (NS_SWIFT_SENDABLE ^)(void))orientationChanged;

/// Turns the device so that its interface is drawn the given way up, as
/// turning it in the hand would. Returns at once; the interface follows in
/// a moment, if the app on the screen turns.
- (BOOL)turnToOrientation:(SDXScreenOrientation)orientation error:(NSError **)error
    NS_SWIFT_NAME(turn(to:));

/// Stops telling of changes.
- (void)stop;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Where a touch is in its life.
typedef NS_ENUM(NSUInteger, SDXTouchPhase) {
    /// The finger has come down.
    SDXTouchPhaseBegan = 0,
    /// The finger has moved, still down.
    SDXTouchPhaseMoved = 1,
    /// The finger has lifted.
    SDXTouchPhaseEnded = 2,
} NS_SWIFT_NAME(SimulatorTouchPhase);

/// The edge of the screen a touch starts from, which makes it a system
/// gesture: from the bottom edge, a swipe up goes home.
typedef NS_ENUM(NSUInteger, SDXScreenEdge) {
    SDXScreenEdgeNone = 0,
    SDXScreenEdgeTop = 1,
    SDXScreenEdgeLeft = 2,
    SDXScreenEdgeBottom = 3,
    SDXScreenEdgeRight = 4,
} NS_SWIFT_NAME(SimulatorScreenEdge);

/// The touch screen of a booted device: touches sent to it reach the device
/// as a finger would.
///
/// It talks to `dtuhidd`, the daemon in the device that takes its input,
/// as Xcode 27's Simulator app does. Just after the device boots the daemon
/// may not be running yet, for some seconds; it is not found until it is.
NS_SWIFT_SENDABLE
@interface SDXSimulatorDigitizer : NSObject

/// Connects to the touch screen of the booted device with the given
/// identifier, and waits, up to two seconds, for it to answer. Blocks.
+ (nullable instancetype)digitizerOfDeviceWithUDID:(NSString *)udid error:(NSError **)error
    NS_SWIFT_NAME(init(deviceUDID:));

/// Whether the connection still stands. Once the device or its daemon has
/// gone it does not come back: connect again.
@property (readonly, getter=isConnected) BOOL connected;

/// Sends one moment of a touch, at a point on the screen given as fractions
/// of its width and height from the top left. Returns at once.
- (void)sendTouchAtPoint:(CGPoint)point phase:(SDXTouchPhase)phase edge:(SDXScreenEdge)edge
    NS_SWIFT_NAME(sendTouch(at:phase:edge:));

/// Closes the connection.
- (void)cancel;

- (instancetype)init NS_UNAVAILABLE;

@end

/// The radius of a screen's corners, as a fraction of its width, read from
/// where its mask turns the surface clear. 0 for a screen with square corners.
///
/// It reads the surface alone, not the device, so it costs only the reading.
CGFloat SDXCornerRadiusFraction(IOSurfaceRef surface) NS_SWIFT_NAME(cornerRadiusFraction(of:));

NS_ASSUME_NONNULL_END
