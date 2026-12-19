#import "SimulatorBridge.h"

#import <dlfcn.h>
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

- (instancetype)initWithUDID:(NSString *)udid name:(NSString *)name runtimeName:(NSString *)runtimeName {
    self = [super init];
    if (self) {
        _udid = [udid copy];
        _name = [name copy];
        _runtimeName = [runtimeName copy];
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
        [devices addObject:[[SDXSimulatorDevice alloc] initWithUDID:udid.UUIDString
                                                               name:SEND(NSString *, device, "name")
                                                        runtimeName:runtimeName ?: @""]];
    }
    [devices sortUsingComparator:^NSComparisonResult(SDXSimulatorDevice *a, SDXSimulatorDevice *b) {
        return [a.name localizedStandardCompare:b.name];
    }];
    return devices;
}

@end

@implementation SDXSimulatorScreen {
    /// The port's descriptor: the screen itself, in the device's process.
    id _display;
    NSUUID *_surfaceCallback;
    NSUUID *_damageCallback;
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
            return [[SDXSimulatorScreen alloc] initWithDisplay:display];
        }
    }
    if (error) {
        *error = failure(@"The simulator has no screen to show.");
    }
    return nil;
}

- (instancetype)initWithDisplay:(id)display {
    self = [super init];
    if (self) {
        _display = display;
        _lock = [NSLock new];
    }
    return self;
}

- (IOSurfaceRef)surface {
    return (__bridge IOSurfaceRef)SEND(id, _display, "maskedFramebufferSurface");
}

- (CGFloat)cornerRadiusFraction {
    IOSurfaceRef surface = self.surface;
    if (!surface || IOSurfaceGetPixelFormat(surface) != 'BGRA') {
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

- (void)startOnQueue:(dispatch_queue_t)queue
      surfaceChanged:(void (^)(IOSurfaceRef))surfaceChanged
             damaged:(void (^)(void))damaged {
    [self stop];
    NSUUID *surfaceCallback = [NSUUID UUID];
    NSUUID *damageCallback = [NSUUID UUID];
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
    [_lock lock];
    _surfaceCallback = surfaceCallback;
    _damageCallback = damageCallback;
    [_lock unlock];
}

- (void)stop {
    [_lock lock];
    NSUUID *surfaceCallback = _surfaceCallback;
    NSUUID *damageCallback = _damageCallback;
    _surfaceCallback = nil;
    _damageCallback = nil;
    [_lock unlock];
    if (surfaceCallback) {
        ((void (*)(id, SEL, NSUUID *))objc_msgSend)(
            _display, sel_registerName("unregisterIOSurfacesChangeCallbackWithUUID:"), surfaceCallback);
    }
    if (damageCallback) {
        ((void (*)(id, SEL, NSUUID *))objc_msgSend)(
            _display, sel_registerName("unregisterDamageRectanglesCallbackWithUUID:"), damageCallback);
    }
}

@end
