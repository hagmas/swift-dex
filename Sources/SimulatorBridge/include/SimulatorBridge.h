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

/// A screen of a booted device, as the IOSurface the device draws into.
///
/// The surface is the screen masked to its shape: its corners are clear, and
/// the Dynamic Island, where a device has one, is drawn in it.
NS_SWIFT_SENDABLE
@interface SDXSimulatorScreen : NSObject

/// Finds the screens built into the booted device with the given
/// identifier, in the order of their display numbers: one for an iPhone or
/// an iPad, two for a device that folds, its outer screen first. Blocks.
///
/// A screen is built in if it has a surface from the start; others, such as
/// one for CarPlay, have none until they are connected.
+ (nullable NSArray<SDXSimulatorScreen *> *)screensOfDeviceWithUDID:(NSString *)udid error:(NSError **)error
    NS_SWIFT_NAME(screens(ofDeviceUDID:));

/// The screen's number among the device's displays, which a touch names to
/// reach it.
@property (readonly) NSUInteger displayID;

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

/// Sends one moment of a touch, at a point on a screen given as fractions
/// of its surface's width and height from the top left. Returns at once.
///
/// `displayID` names the screen: 0 for a device's only screen, a screen's
/// `displayID` on a device with two, which takes a touch only on the one
/// it names.
- (void)sendTouchAtPoint:(CGPoint)point
                   phase:(SDXTouchPhase)phase
                    edge:(SDXScreenEdge)edge
               displayID:(NSUInteger)displayID
    NS_SWIFT_NAME(sendTouch(at:phase:edge:displayID:));

/// Presses the Home button, or lets go of it. Returns at once.
///
/// A device with no such button takes it all the same, and goes home.
- (void)sendHomeButtonDown:(BOOL)down NS_SWIFT_NAME(sendHomeButton(isDown:));

/// Closes the connection.
- (void)cancel;

- (instancetype)init NS_UNAVAILABLE;

@end

/// How far a device that folds is open, as it says itself.
typedef NS_CLOSED_ENUM(NSInteger, SDXSimulatorFoldState) {
    SDXSimulatorFoldStateClosed = 1,
    SDXSimulatorFoldStatePartlyOpen = 2,
    SDXSimulatorFoldStateFlat = 3,
} NS_SWIFT_NAME(SimulatorFoldState);

/// The pose of a booted device that folds, such as an iPhone Duo: opened to
/// an angle and turned as a hand would, and telling how far it is open and
/// which way up it is held.
///
/// The device lights its inner screen once opened past about 150°, and its
/// outer screen once closed past about 120°, about half a second after the
/// hinge moves. It is told through CoreDevice's services in the device, as
/// Xcode 27's Simulator app does. A turn sent as other devices take it, with
/// a screen's `turnToOrientation:`, does nothing to it.
NS_SWIFT_SENDABLE
@interface SDXSimulatorPose : NSObject

/// Connects to the controls of the booted device with the given identifier.
/// Blocks.
+ (nullable instancetype)poseOfDeviceWithUDID:(NSString *)udid error:(NSError **)error
    NS_SWIFT_NAME(init(deviceUDID:));

/// Opens the device to the given angle, in degrees: 0 closed, 180 flat
/// open. Returns at once.
- (void)openToAngle:(double)degrees NS_SWIFT_NAME(open(to:));

/// Turns the device to be held the given way up. Returns at once.
- (void)turnToOrientation:(SDXScreenOrientation)orientation NS_SWIFT_NAME(turn(to:));

/// Starts telling, on the given queue, how far the device is open, and which
/// way up it is held: each at once, and again whenever it changes.
///
/// How far it is open is asked of its hinge, not of which screen it says is
/// lit: closed while it sleeps, it goes on saying its inner screen is.
- (void)startOnQueue:(dispatch_queue_t)queue
    foldStateChanged:(void (NS_SWIFT_SENDABLE ^)(SDXSimulatorFoldState state))foldStateChanged
  orientationChanged:(void (NS_SWIFT_SENDABLE ^)(SDXScreenOrientation orientation))orientationChanged;

/// Stops telling, and closes the connections.
- (void)stop;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Reads which way up a booted device is held.
///
/// It is the device's own, not its interface's, which a screen's
/// `orientation` is: an app that takes no landscape stays portrait however
/// the device is turned. CoreDevice says it when asked, and does not tell of
/// its changes. It changes about 30 ms after the device is turned.
NS_SWIFT_SENDABLE
@interface SDXSimulatorOrientationReader : NSObject

/// Finds the booted device with the given identifier. Blocks.
+ (nullable instancetype)readerOfDeviceWithUDID:(NSString *)udid error:(NSError **)error
    NS_SWIFT_NAME(init(deviceUDID:));

/// Reads the way up the device is held, and replies on the given queue some
/// milliseconds later, or not at all if the device does not say.
///
/// A device that folds does not say it right: `SDXSimulatorPose` tells its.
- (void)readOnQueue:(dispatch_queue_t)queue reply:(void (NS_SWIFT_SENDABLE ^)(SDXScreenOrientation orientation))reply;

/// Closes the connection.
- (void)stop;

- (instancetype)init NS_UNAVAILABLE;

@end

/// The radius of a screen's corners, as a fraction of its width, read from
/// where its mask turns the surface clear. 0 for a screen with square corners.
///
/// It reads the surface alone, not the device, so it costs only the reading.
CGFloat SDXCornerRadiusFraction(IOSurfaceRef surface) NS_SWIFT_NAME(cornerRadiusFraction(of:));

NS_ASSUME_NONNULL_END
