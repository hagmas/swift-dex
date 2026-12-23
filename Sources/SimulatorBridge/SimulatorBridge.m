#import "SimulatorBridge.h"

#import <IOKit/IOCFSerialize.h>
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

+ (NSArray<SDXSimulatorScreen *> *)screensOfDeviceWithUDID:(NSString *)udid error:(NSError **)error {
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
    Protocol *screenProtocol = objc_getProtocol("SimScreen");
    NSMutableArray<SDXSimulatorScreen *> *screens = [NSMutableArray array];
    id io = SEND(id, device, "io");
    for (id port in io ? SEND(NSArray *, io, "ioPorts") : @[]) {
        id display = SEND(id, port, "descriptor");
        if (!renderable || ![display conformsToProtocol:renderable]) {
            continue;
        }
        if (!SEND(id, display, "framebufferSurface")) {
            continue;
        }
        NSUInteger displayID = 0;
        if (screenProtocol && [display conformsToProtocol:screenProtocol]) {
            id properties = SEND(id, display, "screenProperties");
            displayID = properties ? SEND(unsigned int, properties, "screenID") : 0;
        }
        [screens addObject:[[SDXSimulatorScreen alloc] initWithDevice:device display:display displayID:displayID]];
    }
    if (screens.count == 0) {
        if (error) {
            *error = failure(@"The simulator has no screen to show.");
        }
        return nil;
    }
    [screens sortUsingComparator:^NSComparisonResult(SDXSimulatorScreen *a, SDXSimulatorScreen *b) {
        return a.displayID < b.displayID ? NSOrderedAscending
             : a.displayID > b.displayID ? NSOrderedDescending
                                         : NSOrderedSame;
    }];
    return screens;
}

- (instancetype)initWithDevice:(id)device display:(id)display displayID:(NSUInteger)displayID {
    self = [super init];
    if (self) {
        _device = device;
        _display = display;
        _displayID = displayID;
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

/// A message for `dtuhidd`, in the form it takes, for one of its services.
static xpc_object_t hidMessage(NSString *service, const char *type, bool barrier, xpc_object_t payload) {
    xpc_object_t message = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(message, "messageType", type);
    xpc_dictionary_set_bool(message, "isBarrier", barrier);
    xpc_dictionary_set_string(message, "featureIdentifier", service.UTF8String);
    xpc_dictionary_set_value(message, "payload", payload);
    return message;
}

static xpc_object_t digitizerMessage(const char *type, bool barrier, xpc_object_t payload) {
    return hidMessage(SDXDigitizerService, type, barrier, payload);
}

/// Connects to a service in a simulated device, as its own processes would
/// be reached from the host. Returns NULL, with the error set, if the device
/// has no such service yet.
static xpc_connection_t connectToService(id device, NSString *service, NSError **error) {
    // Private to libxpc, for talking to a simulated device's services.
    xpc_endpoint_t (*endpointForPort)(mach_port_t, uint64_t, uint64_t) =
        dlsym(RTLD_DEFAULT, "xpc_endpoint_create_mach_port_4sim");
    void (*enableSimulatorToHost)(xpc_connection_t) = dlsym(RTLD_DEFAULT, "xpc_connection_enable_sim2host_4sim");
    if (!endpointForPort || !enableSimulatorToHost) {
        if (error) {
            *error = failure(@"This system cannot talk to a simulator's services.");
        }
        return NULL;
    }
    NSError *lookupError;
    mach_port_t port = ((mach_port_t (*)(id, SEL, NSString *, NSError **))objc_msgSend)(
        device, sel_registerName("lookup:error:"), service, &lookupError);
    if (port == MACH_PORT_NULL) {
        if (error) {
            *error = lookupError ?: failure(@"The simulator does not offer that yet.");
        }
        return NULL;
    }
    xpc_connection_t connection = xpc_connection_create_from_endpoint(endpointForPort(port, 0, 0));
    // Before the connection is activated, or libxpc stops the process.
    enableSimulatorToHost(connection);
    return connection;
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
    xpc_connection_t connection = connectToService(device, SDXDigitizerService, error);
    if (!connection) {
        return nil;
    }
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

- (void)sendTouchAtPoint:(CGPoint)point
                   phase:(SDXTouchPhase)phase
                    edge:(SDXScreenEdge)edge
               displayID:(NSUInteger)displayID {
    xpc_object_t location = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_double(location, "x", point.x);
    xpc_dictionary_set_double(location, "y", point.y);
    xpc_object_t touch = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_value(touch, "pointOne", location);
    xpc_dictionary_set_uint64(touch, "eventType", phase);
    xpc_dictionary_set_uint64(touch, "edge", edge);
    xpc_dictionary_set_uint64(touch, "target", displayID);
    xpc_connection_send_message(_connection, digitizerMessage("IndigoDigitizerEvent", false, touch));
}

- (void)sendHomeButtonDown:(BOOL)down {
    // The consumer page's Menu, which is what a device takes for its Home
    // button, those that have none included.
    xpc_object_t button = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_uint64(button, "usagePage", 0x0c);
    xpc_dictionary_set_uint64(button, "usageCode", 0x40);
    xpc_dictionary_set_uint64(button, "state", down ? 1 : 2);
    xpc_connection_send_message(_connection, digitizerMessage("IndigoButtonEvent", false, button));
}

- (void)cancel {
    atomic_store(&_connected, false);
    xpc_connection_cancel(_connection);
}

- (void)dealloc {
    xpc_connection_cancel(_connection);
}

@end

/// The service in a device that takes events of its own kinds, the hinge's
/// among them.
static NSString *const SDXVendorService = @"com.apple.coredevice.feature.remote.hid.vendordefined";

/// The service in a device that tells of its displays as they change.
static NSString *const SDXDisplayUpdatesService = @"com.apple.coredevice.feature.displayinfoupdates";

/// CoreDevice's version, which its requests carry, as its framework's bundle
/// gives it.
static xpc_object_t coreDeviceVersion(void) {
    NSString *string = [NSDictionary
        dictionaryWithContentsOfFile:@"/Library/Developer/PrivateFrameworks/CoreDevice.framework/Resources/Info.plist"]
        [@"CFBundleVersion"];
    if (string.length == 0) {
        string = @"1";
    }
    NSArray<NSString *> *parts = [string componentsSeparatedByString:@"."];
    xpc_object_t components = xpc_array_create(NULL, 0);
    for (NSString *part in parts) {
        xpc_array_set_uint64(components, XPC_ARRAY_APPEND, (uint64_t)part.longLongValue);
    }
    xpc_object_t version = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_value(version, "components", components);
    xpc_dictionary_set_int64(version, "originalComponentsCount", (int64_t)parts.count);
    xpc_dictionary_set_string(version, "stringValue", string.UTF8String);
    return version;
}

/// A request to one of CoreDevice's services in a device, in the form it
/// takes.
static xpc_object_t coreDeviceRequest(const char *action, NSString *udid, xpc_object_t input) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(request, "CoreDevice.actionIdentifier", action);
    xpc_dictionary_set_string(request, "CoreDevice.deviceIdentifier", udid.UTF8String);
    xpc_dictionary_set_string(request, "CoreDevice.invocationIdentifier", NSUUID.UUID.UUIDString.UTF8String);
    xpc_dictionary_set_int64(request, "CoreDevice.CoreDeviceDDIProtocolVersion", 1);
    xpc_dictionary_set_value(request, "CoreDevice.coreDeviceVersion", coreDeviceVersion());
    xpc_dictionary_set_value(request, "CoreDevice.input", input);
    return request;
}

/// The built-in display a list of CoreDevice's display info says is lit,
/// or -1 if it names none.
static NSInteger litDisplay(xpc_object_t displays) {
    __block NSInteger lit = -1;
    if (!displays || xpc_get_type(displays) != XPC_TYPE_ARRAY) {
        return lit;
    }
    xpc_array_apply(displays, ^bool(size_t index, xpc_object_t display) {
        xpc_object_t type = xpc_dictionary_get_value(display, "type");
        if (type && xpc_dictionary_get_value(type, "integrated") && xpc_dictionary_get_bool(display, "active")) {
            lit = (NSInteger)xpc_dictionary_get_uint64(display, "displayId");
            return false;
        }
        return true;
    });
    return lit;
}

/// The service in a device that folds that tells how it is held.
static NSString *const SDXMotionService = @"com.apple.coredevice.feature.monitormotion";

/// The way up a device is held, in what its motion stream says, or 0 if that
/// is flat or unknown. Its numbers are UIKit's for a device's orientation.
static NSInteger heldOrientation(xpc_object_t state) {
    xpc_object_t properties = xpc_dictionary_get_value(state, "properties");
    xpc_object_t held = properties && xpc_get_type(properties) == XPC_TYPE_DICTIONARY
        ? xpc_dictionary_get_value(properties, "propertyA")
        : NULL;
    if (!held || xpc_get_type(held) != XPC_TYPE_DICTIONARY) {
        return 0;
    }
    switch (xpc_dictionary_get_int64(held, "int")) {
    case 1:
        return SDXScreenOrientationPortrait;
    case 2:
        return SDXScreenOrientationPortraitUpsideDown;
    case 3:
        return SDXScreenOrientationLandscapeLeft;
    case 4:
        return SDXScreenOrientationLandscapeRight;
    default:
        return 0;
    }
}

/// Opens one of CoreDevice's streams from a device, and passes on the newest
/// of what each push carries, on a queue of the stream's own: what is so now
/// at once, then every change. Returns NULL if the device has no such
/// service.
static xpc_connection_t openStream(
    id device, NSString *udid, NSString *service, const char *action, void (^pushed)(xpc_object_t element)) {
    xpc_connection_t stream = connectToService(device, service, NULL);
    if (!stream) {
        return NULL;
    }
    xpc_connection_set_target_queue(
        stream, dispatch_queue_create("SwiftDexPresenter.simulator.stream", DISPATCH_QUEUE_SERIAL));
    xpc_connection_set_event_handler(stream, ^(xpc_object_t event) {
        if (xpc_get_type(event) != XPC_TYPE_DICTIONARY) {
            return;
        }
        xpc_object_t status = xpc_dictionary_get_value(event, "CoreDevice.XPCMessageKey.sideChannelStatus");
        xpc_object_t pushing = status ? xpc_dictionary_get_value(status, "pushing") : NULL;
        xpc_object_t elements = pushing ? xpc_dictionary_get_value(pushing, "elements") : NULL;
        size_t count = elements && xpc_get_type(elements) == XPC_TYPE_ARRAY ? xpc_array_get_count(elements) : 0;
        xpc_object_t newest = count > 0 ? xpc_array_get_value(elements, count - 1) : NULL;
        if (newest && xpc_get_type(newest) == XPC_TYPE_DICTIONARY) {
            pushed(newest);
        }
        // Each push wants an answer before the device sends the next.
        xpc_object_t reply = xpc_dictionary_create_reply(event);
        xpc_connection_t connection = xpc_dictionary_get_remote_connection(event);
        if (reply && connection) {
            xpc_dictionary_set_bool(reply, "CoreDevice.XPCMessageKey.cancellationRequested", false);
            xpc_connection_send_message(connection, reply);
        }
    });
    xpc_connection_activate(stream);

    xpc_object_t proxy = xpc_dictionary_create(NULL, NULL, 0);
    uuid_t channel;
    [NSUUID.UUID getUUIDBytes:channel];
    xpc_dictionary_set_uuid(proxy, "sideChannel", channel);
    xpc_object_t input = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_value(input, "actualInput", xpc_dictionary_create(NULL, NULL, 0));
    xpc_dictionary_set_value(input, "streamProxy", proxy);
    // Answered only when the stream ends.
    xpc_connection_send_message_with_reply(
        stream, coreDeviceRequest(action, udid, input), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0),
        ^(xpc_object_t reply) {
        });
    return stream;
}

@implementation SDXSimulatorPose {
    id _device;
    NSString *_udid;
    xpc_connection_t _vendor;
    /// The streams open now.
    NSArray<xpc_connection_t> *_streams;
    NSLock *_lock;
}

+ (instancetype)poseOfDeviceWithUDID:(NSString *)udid error:(NSError **)error {
    id device = deviceWithUDID(udid, error);
    if (!device) {
        return nil;
    }
    xpc_connection_t vendor = connectToService(device, SDXVendorService, error);
    if (!vendor) {
        return nil;
    }
    xpc_connection_set_target_queue(
        vendor, dispatch_queue_create("SwiftDexPresenter.simulator.pose", DISPATCH_QUEUE_SERIAL));
    xpc_connection_set_event_handler(vendor, ^(xpc_object_t event) {
    });
    xpc_connection_activate(vendor);
    return [[SDXSimulatorPose alloc] initWithDevice:device udid:udid vendor:vendor];
}

- (instancetype)initWithDevice:(id)device udid:(NSString *)udid vendor:(xpc_connection_t)vendor {
    self = [super init];
    if (self) {
        _device = device;
        _udid = [udid copy];
        _vendor = vendor;
        _lock = [NSLock new];
    }
    return self;
}

- (void)openToAngle:(double)degrees {
    [self sendControl:@"hinge-slider-control" type:@"range" value:@(MIN(MAX(degrees, 0), 180))];
}

- (void)turnToOrientation:(SDXScreenOrientation)orientation {
    NSString *name;
    switch (orientation) {
    case SDXScreenOrientationPortrait:
        name = @"portrait";
        break;
    case SDXScreenOrientationPortraitUpsideDown:
        name = @"pud";
        break;
    case SDXScreenOrientationLandscapeRight:
        name = @"landscape-right";
        break;
    case SDXScreenOrientationLandscapeLeft:
        name = @"landscape-left";
        break;
    }
    if (name) {
        [self sendControl:@"orientation-picker-control" type:@"enum" value:name];
    }
}

/// Sends what one of the Simulator app's controls for the device would: a
/// report of the virtual machine's own, serialized as IOKit does.
- (void)sendControl:(NSString *)source type:(NSString *)type value:(id)value {
    NSDictionary *report = @{
        @"provider": @"com.apple.Virtualization.VirtualMachines",
        @"source": source,
        @"type": type,
        @"value": value,
    };
    CFDataRef data = IOCFSerialize((__bridge CFTypeRef)report, kIOCFSerializeToBinary);
    if (!data) {
        return;
    }
    xpc_object_t payload = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_uint64(payload, "usagePage", 0xff61);
    xpc_dictionary_set_uint64(payload, "usage", 0x5b);
    xpc_dictionary_set_uint64(payload, "version", 0);
    xpc_dictionary_set_data(payload, "data", CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
    CFRelease(data);
    xpc_connection_send_message(_vendor, hidMessage(SDXVendorService, "IndigoVendorDefinedEvent", false, payload));
}

- (void)startOnQueue:(dispatch_queue_t)queue
    litScreenChanged:(void (^)(NSUInteger))litScreenChanged
  orientationChanged:(void (^)(SDXScreenOrientation))orientationChanged {
    [self stopStreams];
    NSMutableArray<xpc_connection_t> *streams = [NSMutableArray array];
    __block NSInteger lastLit = -1;
    xpc_connection_t displays = openStream(
        _device, _udid, SDXDisplayUpdatesService, "com.apple.coredevice.action.displayinfoupdates",
        ^(xpc_object_t element) {
            NSInteger lit = litDisplay(xpc_dictionary_get_value(element, "displays"));
            if (lit >= 0 && lit != lastLit) {
                lastLit = lit;
                dispatch_async(queue, ^{
                    litScreenChanged((NSUInteger)lit);
                });
            }
        });
    if (displays) {
        [streams addObject:displays];
    }
    __block NSInteger lastOrientation = 0;
    xpc_connection_t motion = openStream(
        _device, _udid, SDXMotionService, "com.apple.coredevice.action.streamdevicemotionstate",
        ^(xpc_object_t element) {
            NSInteger orientation = heldOrientation(element);
            if (orientation != 0 && orientation != lastOrientation) {
                lastOrientation = orientation;
                dispatch_async(queue, ^{
                    orientationChanged((SDXScreenOrientation)orientation);
                });
            }
        });
    if (motion) {
        [streams addObject:motion];
    }
    [_lock lock];
    _streams = streams;
    [_lock unlock];
}

- (void)stopStreams {
    [_lock lock];
    NSArray<xpc_connection_t> *streams = _streams;
    _streams = nil;
    [_lock unlock];
    for (xpc_connection_t stream in streams) {
        xpc_connection_cancel(stream);
    }
}

- (void)stop {
    [self stopStreams];
    xpc_connection_cancel(_vendor);
}

- (void)dealloc {
    [self stop];
}

@end

/// The service in a device that says what its displays are, and how it is
/// held.
static NSString *const SDXDisplayInfoService = @"com.apple.coredevice.feature.getdisplayinfo";

/// The way up the device is held, as CoreDevice names it, or 0 for a name
/// that is none of the four.
///
/// The names are the interface's: held so, an app that turns draws its
/// interface with the orientation of the same name.
static NSInteger orientationNamed(const char *name) {
    NSDictionary<NSString *, NSNumber *> *orientations = @{
        @"portrait": @(SDXScreenOrientationPortrait),
        @"portraitUpsideDown": @(SDXScreenOrientationPortraitUpsideDown),
        @"landscapeRight": @(SDXScreenOrientationLandscapeRight),
        @"landscapeLeft": @(SDXScreenOrientationLandscapeLeft),
    };
    return name ? orientations[@(name)].integerValue : 0;
}

@implementation SDXSimulatorOrientationReader {
    id _device;
    NSString *_udid;
    xpc_connection_t _connection;
    NSLock *_lock;
}

+ (instancetype)readerOfDeviceWithUDID:(NSString *)udid error:(NSError **)error {
    id device = deviceWithUDID(udid, error);
    if (!device) {
        return nil;
    }
    SDXSimulatorOrientationReader *reader = [[SDXSimulatorOrientationReader alloc] init];
    reader->_device = device;
    reader->_udid = [udid copy];
    reader->_lock = [NSLock new];
    return reader;
}

/// The connection to read through, made when there is none yet, or none
/// any more.
- (xpc_connection_t)connection {
    [_lock lock];
    if (!_connection) {
        _connection = connectToService(_device, SDXDisplayInfoService, NULL);
        if (_connection) {
            xpc_connection_set_event_handler(_connection, ^(xpc_object_t event) {
            });
            xpc_connection_activate(_connection);
        }
    }
    xpc_connection_t connection = _connection;
    [_lock unlock];
    return connection;
}

/// Drops a connection that failed, so that the next read makes another.
- (void)drop:(xpc_connection_t)connection {
    [_lock lock];
    if (_connection == connection) {
        _connection = NULL;
    }
    [_lock unlock];
    xpc_connection_cancel(connection);
}

- (void)readOnQueue:(dispatch_queue_t)queue reply:(void (^)(SDXScreenOrientation))reply {
    xpc_connection_t connection = [self connection];
    if (!connection) {
        return;
    }
    xpc_object_t request = coreDeviceRequest(
        "com.apple.coredevice.action.displayinfo", _udid, xpc_dictionary_create(NULL, NULL, 0));
    xpc_connection_send_message_with_reply(connection, request, queue, ^(xpc_object_t answer) {
        if (xpc_get_type(answer) != XPC_TYPE_DICTIONARY) {
            [self drop:connection];
            return;
        }
        xpc_object_t output = xpc_dictionary_get_value(answer, "CoreDevice.output");
        xpc_object_t held = output && xpc_get_type(output) == XPC_TYPE_DICTIONARY
            ? xpc_dictionary_get_value(output, "orientation")
            : NULL;
        if (!held || xpc_get_type(held) != XPC_TYPE_DICTIONARY) {
            return;
        }
        // Lying flat, a device keeps the way up it was last held.
        NSInteger orientation = orientationNamed(xpc_dictionary_get_string(held, "currentDeviceNonFlatOrientation"));
        if (orientation != 0) {
            reply((SDXScreenOrientation)orientation);
        }
    });
}

- (void)stop {
    [_lock lock];
    xpc_connection_t connection = _connection;
    _connection = NULL;
    [_lock unlock];
    if (connection) {
        xpc_connection_cancel(connection);
    }
}

- (void)dealloc {
    [self stop];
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
