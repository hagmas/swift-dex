#import "SimulatorBridge.h"

#import <dlfcn.h>
#import <mach/mach.h>
#import <stdatomic.h>
#import <xpc/xpc.h>
#import <objc/message.h>
#import <objc/runtime.h>

NSErrorDomain const SDXSimulatorErrorDomain = @"SwiftDexPresenter.Simulator";

// CoreSimulator's objects are proxies for objects in another process, which
// key-value coding does not reach: their methods are sent directly.
#define SEND(type, object, selector) ((type (*)(id, SEL))objc_msgSend)(object, sel_registerName(selector))

static NSError *failure(NSString *description) {
    return [NSError errorWithDomain:SDXSimulatorErrorDomain
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

/// The developer directory `xcode-select` points at, as `xcrun` finds it.
static NSString *developerDirectory(void) {
    NSString *fromEnvironment = NSProcessInfo.processInfo.environment[@"DEVELOPER_DIR"];
    if (fromEnvironment.length > 0) {
        return fromEnvironment;
    }
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/xcode-select"];
    task.arguments = @[@"-p"];
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    if ([task launchAndReturnError:nil]) {
        NSData *output = [pipe.fileHandleForReading readDataToEndOfFile];
        [task waitUntilExit];
        NSString *path = [[NSString alloc] initWithData:output encoding:NSUTF8StringEncoding];
        path = [path stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (task.terminationStatus == 0 && path.length > 0) {
            return path;
        }
    }
    return @"/Applications/Xcode.app/Contents/Developer";
}

/// The default device set, loading the frameworks the first time.
static id deviceSet(NSError **error) {
    static id set;
    static NSError *setError;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *developer = developerDirectory();
        if (!dlopen("/Library/Developer/PrivateFrameworks/CoreSimulator.framework/CoreSimulator", RTLD_NOW)) {
            setError = failure(@"CoreSimulator is not installed. Install Xcode to show a simulator.");
            return;
        }
        NSString *simulatorKit = [developer
            stringByAppendingPathComponent:@"../SharedFrameworks/SimulatorKit.framework/SimulatorKit"];
        dlopen(simulatorKit.UTF8String, RTLD_NOW);
        Class contextClass = NSClassFromString(@"SimServiceContext");
        SEL contextSelector = sel_registerName("sharedServiceContextForDeveloperDir:error:");
        if (![contextClass respondsToSelector:contextSelector]) {
            setError = failure(@"This CoreSimulator is not one SwiftDex knows how to talk to.");
            return;
        }
        NSError *contextError;
        id context = ((id (*)(id, SEL, id, NSError **))objc_msgSend)(
            contextClass, contextSelector, developer, &contextError);
        if (!context) {
            setError = contextError ?: failure(@"CoreSimulator could not be reached.");
            return;
        }
        NSError *setLookupError;
        set = ((id (*)(id, SEL, NSError **))objc_msgSend)(
            context, sel_registerName("defaultDeviceSetWithError:"), &setLookupError);
        if (!set) {
            setError = setLookupError ?: failure(@"CoreSimulator has no device set.");
        }
    });
    if (!set && error) {
        *error = setError;
    }
    return set;
}

/// The device with the given identifier, booted or not.
static id deviceWithUDID(NSString *udid, NSError **error) {
    id set = deviceSet(error);
    if (!set) {
        return nil;
    }
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:udid];
    id device = uuid ? SEND(NSDictionary *, set, "devicesByUDID")[uuid] : nil;
    if (!device && error) {
        *error = failure([NSString stringWithFormat:@"There is no simulator %@.", udid]);
    }
    return device;
}

/// CoreSimulator's state for a booted device.
static const NSUInteger SDXDeviceStateBooted = 3;

@implementation SDXSimulatorDevice

- (instancetype)initWithUDID:(NSString *)udid
                        name:(NSString *)name
                 runtimeName:(NSString *)runtimeName
                      family:(SDXDeviceFamily)family {
    self = [super init];
    if (self) {
        _udid = [udid copy];
        _name = [name copy];
        _runtimeName = [runtimeName copy];
        _family = family;
    }
    return self;
}

+ (NSArray<SDXSimulatorDevice *> *)bootedDevicesWithError:(NSError **)error {
    id set = deviceSet(error);
    if (!set) {
        return nil;
    }
    NSMutableArray<SDXSimulatorDevice *> *devices = [NSMutableArray array];
    for (id device in SEND(NSArray *, set, "devices")) {
        if (SEND(NSUInteger, device, "state") != SDXDeviceStateBooted) {
            continue;
        }
        NSUUID *udid = SEND(NSUUID *, device, "UDID");
        id runtime = SEND(id, device, "runtime");
        NSString *runtimeName = runtime ? SEND(NSString *, runtime, "name") : @"";
        // The device type's product family: 1 for iPhone, 2 for iPad.
        id type = SEND(id, device, "deviceType");
        int family = type ? SEND(int, type, "productFamilyID") : 1;
        [devices addObject:[[SDXSimulatorDevice alloc] initWithUDID:udid.UUIDString
                                                               name:SEND(NSString *, device, "name")
                                                        runtimeName:runtimeName ?: @""
                                                             family:family == 2 ? SDXDeviceFamilyTablet
                                                                                : SDXDeviceFamilyPhone]];
    }
    [devices sortUsingComparator:^NSComparisonResult(SDXSimulatorDevice *a, SDXSimulatorDevice *b) {
        return [a.name localizedStandardCompare:b.name];
    }];
    return devices;
}

@end

@implementation SDXSimulatorScreen {
    /// The device whose screen it is.
    id _device;
    /// The port's descriptor: the screen itself, in the device's process.
    id _display;
    NSUUID *_surfaceCallback;
    NSUUID *_damageCallback;
    NSUUID *_propertiesCallback;
    NSLock *_lock;
}

+ (instancetype)screenOfDeviceWithUDID:(NSString *)udid error:(NSError **)error {
    id device = deviceWithUDID(udid, error);
    if (!device) {
        return nil;
    }
    if (SEND(NSUInteger, device, "state") != SDXDeviceStateBooted) {
        if (error) {
            *error = failure(@"The simulator is not running.");
        }
        return nil;
    }
    Protocol *renderable = objc_getProtocol("SimDisplayIOSurfaceRenderable");
    id io = SEND(id, device, "io");
    for (id port in io ? SEND(NSArray *, io, "ioPorts") : @[]) {
        id display = SEND(id, port, "descriptor");
        if (!renderable || ![display conformsToProtocol:renderable]) {
            continue;
        }
        // The main screen is the one with a surface; others, such as one
        // for CarPlay, have none until they are connected.
        if (SEND(id, display, "framebufferSurface")) {
            return [[SDXSimulatorScreen alloc] initWithDevice:device display:display];
        }
    }
    if (error) {
        *error = failure(@"The simulator has no screen to show.");
    }
    return nil;
}

- (instancetype)initWithDevice:(id)device display:(id)display {
    self = [super init];
    if (self) {
        _device = device;
        _display = display;
        _lock = [NSLock new];
    }
    return self;
}

- (IOSurfaceRef)surface {
    return (__bridge IOSurfaceRef)SEND(id, _display, "maskedFramebufferSurface");
}

- (SDXScreenOrientation)orientation {
    // The screen's properties, in the service: `SimScreen`'s. Reading them
    // is safe; registering `SimScreen`'s own callbacks is not, which brought
    // the rendering service down (2026-12, Xcode 27), so changes are heard
    // through `SimDisplayRenderable`'s instead.
    Protocol *screen = objc_getProtocol("SimScreen");
    if (!screen || ![_display conformsToProtocol:screen]) {
        return SDXScreenOrientationPortrait;
    }
    id properties = SEND(id, _display, "screenProperties");
    NSUInteger orientation = properties ? SEND(unsigned int, properties, "uiOrientation") : 0;
    if (orientation < SDXScreenOrientationPortrait || orientation > SDXScreenOrientationLandscapeLeft) {
        return SDXScreenOrientationPortrait;
    }
    return (SDXScreenOrientation)orientation;
}

- (BOOL)turnToOrientation:(SDXScreenOrientation)orientation error:(NSError **)error {
    NSError *lookupError;
    mach_port_t port = ((mach_port_t (*)(id, SEL, NSString *, NSError **))objc_msgSend)(
        _device, sel_registerName("lookup:error:"), @"PurpleWorkspacePort", &lookupError);
    if (port == MACH_PORT_NULL) {
        if (error) {
            *error = lookupError ?: failure(@"The simulator cannot be turned now.");
        }
        return NO;
    }
    // The device takes the landscape numbers the other way round from how
    // its interface reports them.
    uint32_t turned = (uint32_t)orientation;
    if (orientation == SDXScreenOrientationLandscapeLeft) {
        turned = SDXScreenOrientationLandscapeRight;
    }
    else if (orientation == SDXScreenOrientationLandscapeRight) {
        turned = SDXScreenOrientationLandscapeLeft;
    }
    // A GraphicsServices event, "device orientation changed" from the host,
    // as Xcode's Simulator app and idb send it.
    uint8_t message[112] = {0};
    uint32_t fields[][2] = {
        {0x00, MACH_MSG_TYPE_COPY_SEND},  // msgh_bits
        {0x04, 108},                      // msgh_size
        {0x14, 0x7B},                     // msgh_id
        {0x18, 50 | 0x20000},             // the event's type
        {0x48, 4},                        // the size of what follows
        {0x4C, turned},
    };
    for (size_t i = 0; i < sizeof fields / sizeof fields[0]; i++) {
        memcpy(message + fields[i][0], &fields[i][1], sizeof(uint32_t));
    }
    mach_msg_header_t *header = (mach_msg_header_t *)message;
    header->msgh_remote_port = port;
    kern_return_t result = mach_msg(
        header, MACH_SEND_MSG | MACH_SEND_TIMEOUT, header->msgh_size, 0, MACH_PORT_NULL, 500, MACH_PORT_NULL);
    if (result != KERN_SUCCESS) {
        if (error) {
            *error = failure(@"The simulator did not take the turn.");
        }
        return NO;
    }
    return YES;
}

- (void)startOnQueue:(dispatch_queue_t)queue
      surfaceChanged:(void (^)(IOSurfaceRef))surfaceChanged
             damaged:(void (^)(void))damaged
  orientationChanged:(void (^)(void))orientationChanged {
    [self stop];
    NSUUID *surfaceCallback = [NSUUID UUID];
    NSUUID *damageCallback = [NSUUID UUID];
    NSUUID *propertiesCallback = [NSUUID UUID];
    __weak SDXSimulatorScreen *weakSelf = self;
    ((void (*)(id, SEL, NSUUID *, id))objc_msgSend)(
        _display,
        sel_registerName("registerCallbackWithUUID:ioSurfacesChangeCallback:"),
        surfaceCallback,
        ^(id framebuffer, id masked) {
            dispatch_async(queue, ^{
                surfaceChanged(weakSelf.surface);
            });
        });
    ((void (*)(id, SEL, NSUUID *, id))objc_msgSend)(
        _display,
        sel_registerName("registerCallbackWithUUID:damageRectanglesCallback:"),
        damageCallback,
        ^(id rectangles) {
            dispatch_async(queue, damaged);
        });
    ((void (*)(id, SEL, NSUUID *, id))objc_msgSend)(
        _display,
        sel_registerName("registerCallbackWithUUID:displayPropertiesChanged:"),
        propertiesCallback,
        ^(id properties) {
            dispatch_async(queue, orientationChanged);
        });
    [_lock lock];
    _surfaceCallback = surfaceCallback;
    _damageCallback = damageCallback;
    _propertiesCallback = propertiesCallback;
    [_lock unlock];
}

- (void)stop {
    [_lock lock];
    NSUUID *surfaceCallback = _surfaceCallback;
    NSUUID *damageCallback = _damageCallback;
    NSUUID *propertiesCallback = _propertiesCallback;
    _surfaceCallback = nil;
    _damageCallback = nil;
    _propertiesCallback = nil;
    [_lock unlock];
    if (surfaceCallback) {
        ((void (*)(id, SEL, NSUUID *))objc_msgSend)(
            _display, sel_registerName("unregisterIOSurfacesChangeCallbackWithUUID:"), surfaceCallback);
    }
    if (damageCallback) {
        ((void (*)(id, SEL, NSUUID *))objc_msgSend)(
            _display, sel_registerName("unregisterDamageRectanglesCallbackWithUUID:"), damageCallback);
    }
    if (propertiesCallback) {
        ((void (*)(id, SEL, NSUUID *))objc_msgSend)(
            _display, sel_registerName("unregisterDisplayPropertiesChangedCallbackWithUUID:"), propertiesCallback);
    }
}

@end

/// The service in a device that takes its touches.
static NSString *const SDXDigitizerService = @"com.apple.coredevice.feature.remote.hid.digitizer";

/// A message for `dtuhidd`, in the form it takes.
static xpc_object_t digitizerMessage(const char *type, bool barrier, xpc_object_t payload) {
    xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(message, "messageType", type);
    xpc_dictionary_set_bool(message, "isBarrier", barrier);
    xpc_dictionary_set_string(message, "featureIdentifier", SDXDigitizerService.UTF8String);
    xpc_dictionary_set_value(message, "payload", payload);
    return message;
}

@implementation SDXSimulatorDigitizer {
    xpc_connection_t _connection;
    atomic_bool _connected;
}

+ (instancetype)digitizerOfDeviceWithUDID:(NSString *)udid error:(NSError **)error {
    id device = deviceWithUDID(udid, error);
    if (!device) {
        return nil;
    }
    // Private to libxpc, for talking to a simulated device's services.
    xpc_endpoint_t (*endpointForPort)(mach_port_t, uint64_t, uint64_t) =
        dlsym(RTLD_DEFAULT, "xpc_endpoint_create_mach_port_4sim");
    void (*enableSimulatorToHost)(xpc_connection_t) = dlsym(RTLD_DEFAULT, "xpc_connection_enable_sim2host_4sim");
    if (!endpointForPort || !enableSimulatorToHost) {
        if (error) {
            *error = failure(@"This system cannot send touches to a simulator.");
        }
        return nil;
    }
    NSError *lookupError;
    mach_port_t port = ((mach_port_t (*)(id, SEL, NSString *, NSError **))objc_msgSend)(
        device, sel_registerName("lookup:error:"), SDXDigitizerService, &lookupError);
    if (port == MACH_PORT_NULL) {
        if (error) {
            *error = lookupError ?: failure(@"The simulator takes no touches yet.");
        }
        return nil;
    }
    xpc_connection_t connection = xpc_connection_create_from_endpoint(endpointForPort(port, 0, 0));
    // Before the connection is activated, or libxpc stops the process.
    enableSimulatorToHost(connection);
    SDXSimulatorDigitizer *digitizer = [[SDXSimulatorDigitizer alloc] initWithConnection:connection];
    if (![digitizer answers]) {
        [digitizer cancel];
        if (error) {
            *error = failure(@"The simulator does not answer touches yet.");
        }
        return nil;
    }
    return digitizer;
}

- (instancetype)initWithConnection:(xpc_connection_t)connection {
    self = [super init];
    if (self) {
        _connection = connection;
        atomic_init(&_connected, true);
        xpc_connection_set_target_queue(
            connection, dispatch_queue_create("SwiftDexPresenter.simulator.touches", DISPATCH_QUEUE_SERIAL));
        __weak SDXSimulatorDigitizer *weakSelf = self;
        xpc_connection_set_event_handler(connection, ^(xpc_object_t event) {
            if (xpc_get_type(event) == XPC_TYPE_ERROR) {
                SDXSimulatorDigitizer *digitizer = weakSelf;
                if (digitizer) {
                    atomic_store(&digitizer->_connected, false);
                }
            }
        });
        xpc_connection_activate(connection);
    }
    return self;
}

/// Whether the daemon answers: a port can be found while nothing behind it
/// reads, and then touches are dropped without a word. A key with no usage
/// is sent as a barrier, which it answers, as idb does.
- (BOOL)answers {
    xpc_object_t key = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_uint64(key, "usageCode", 0);
    xpc_dictionary_set_uint64(key, "state", 2);
    dispatch_semaphore_t answered = dispatch_semaphore_create(0);
    __block BOOL answers = NO;
    xpc_connection_send_message_with_reply(
        _connection,
        digitizerMessage("IndigoKeyboardButtonEvent", true, key),
        dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0),
        ^(xpc_object_t reply) {
            answers = xpc_get_type(reply) != XPC_TYPE_ERROR;
            dispatch_semaphore_signal(answered);
        });
    if (dispatch_semaphore_wait(answered, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0) {
        return NO;
    }
    return answers;
}

- (BOOL)isConnected {
    return atomic_load(&_connected);
}

- (void)sendTouchAtPoint:(CGPoint)point phase:(SDXTouchPhase)phase edge:(SDXScreenEdge)edge {
    xpc_object_t location = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_double(location, "x", point.x);
    xpc_dictionary_set_double(location, "y", point.y);
    xpc_object_t touch = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_value(touch, "pointOne", location);
    xpc_dictionary_set_uint64(touch, "eventType", phase);
    xpc_dictionary_set_uint64(touch, "edge", edge);
    xpc_dictionary_set_uint64(touch, "target", 0);
    xpc_connection_send_message(_connection, digitizerMessage("IndigoDigitizerEvent", false, touch));
}

- (void)cancel {
    atomic_store(&_connected, false);
    xpc_connection_cancel(_connection);
}

- (void)dealloc {
    xpc_connection_cancel(_connection);
}

@end

CGFloat SDXCornerRadiusFraction(IOSurfaceRef surface) {
    if (IOSurfaceGetPixelFormat(surface) != 'BGRA') {
        return 0;
    }
    size_t width = IOSurfaceGetWidth(surface);
    size_t height = IOSurfaceGetHeight(surface);
    size_t rowBytes = IOSurfaceGetBytesPerRow(surface);
    // Walk in from the top-left corner along the diagonal to the first pixel
    // the mask leaves opaque. A circle of radius r meets the diagonal
    // r(1 - 1/√2) in from the corner.
    size_t inset = 0;
    IOSurfaceLock(surface, kIOSurfaceLockReadOnly, NULL);
    const uint8_t *base = IOSurfaceGetBaseAddress(surface);
    size_t limit = MIN(width, height) / 2;
    while (inset < limit && base[inset * rowBytes + inset * 4 + 3] < 128) {
        inset += 1;
    }
    IOSurfaceUnlock(surface, kIOSurfaceLockReadOnly, NULL);
    if (inset == 0 || inset == limit) {
        return 0;
    }
    return (CGFloat)inset / (1 - M_SQRT1_2) / (CGFloat)width;
}
