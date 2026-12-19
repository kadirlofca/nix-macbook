// mac-settings: applies Mac settings that have no preferences file, through the
// private frameworks System Settings itself uses. Run as the logged-in user.
//
//   mac-settings [--display-auto 0|1] [--display-resolution default|more-space]
//                [--keyboard-auto 0|1] [--keyboard-brightness 0-1]
//                [--keyboard-idle-dim SECONDS]
//                [--night-shift off|sunset] [--night-shift-strength 0-1]
//                [--charge-limit off|80-100]
//                [--finder-favorite FOLDER] [--continuity-camera 0|1]
//
// display:     DisplayServices ambient light compensation ("Automatically
//              adjust brightness") on the built-in display. Resolution:
//              "Default" or "More Space" in Displays (public CoreGraphics)
// continuity camera: AVFCapture's shared camera defaults, the store System
//              Settings writes ("Continuity Camera" in AirDrop & Continuity)
// keyboard:    CoreBrightness KeyboardBrightnessClient (auto-adjust in low light,
//              brightness, seconds of inactivity before the backlight turns off)
// night shift: CoreBrightness CBBlueLightClient (schedule, colour temperature)
// charge limit: PowerUI PowerUISmartChargeClient (macOS 26.4+, 80-100 in 5s)
// finder favorite: CoreServices LSSharedFileList (public but deprecated); adds
//              FOLDER to the end of Finder's sidebar Favorites if it isn't there
//
// Each call was tested on macOS 26.6 (2026-12-17). Private APIs can change in
// any macOS update; then this prints an error and exits non-zero, and nothing
// else is affected.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreServices/CoreServices.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/message.h>
#import <dlfcn.h>

typedef struct { int hour; int minute; } BLTime;
typedef struct {
  BOOL active; BOOL enabled; BOOL sunSchedulePermitted; int mode;
  BLTime from; BLTime to; unsigned long long disableFlags; BOOL available;
} BLStatus;

static int failures = 0;

static void fail(NSString *what) {
  fprintf(stderr, "mac-settings: %s\n", what.UTF8String);
  failures++;
}

// The clients talk to system daemons asynchronously; let the run loop deliver.
static void settle(void) {
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
}

static id instance(NSString *framework, NSString *className) {
  NSString *path = [NSString stringWithFormat:
      @"/System/Library/PrivateFrameworks/%@.framework/%@", framework, framework];
  if (!dlopen(path.UTF8String, RTLD_NOW)) {
    fail([NSString stringWithFormat:@"cannot load %@", framework]);
    return nil;
  }
  Class cls = NSClassFromString(className);
  if (!cls) {
    fail([NSString stringWithFormat:@"%@ not found", className]);
    return nil;
  }
  return cls;
}

static void displayAuto(int enable) {
  void *ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW);
  int (*has)(CGDirectDisplayID) = ds ? dlsym(ds, "DisplayServicesHasAmbientLightCompensation") : NULL;
  int (*get)(CGDirectDisplayID, bool *) = ds ? dlsym(ds, "DisplayServicesAmbientLightCompensationEnabled") : NULL;
  int (*set)(CGDirectDisplayID, bool) = ds ? dlsym(ds, "DisplayServicesEnableAmbientLightCompensation") : NULL;
  if (!has || !get || !set) { fail(@"cannot load DisplayServices"); return; }
  CGDirectDisplayID displays[16];
  uint32_t count = 0;
  CGGetOnlineDisplayList(16, displays, &count);
  int found = 0;
  for (uint32_t i = 0; i < count; i++) {
    if (!CGDisplayIsBuiltin(displays[i]) || !has(displays[i])) continue;
    found++;
    if (set(displays[i], enable == 1) != 0) fail(@"display: setting auto-brightness failed");
    usleep(300000);
    bool now = false;
    get(displays[i], &now);
    printf("display %u: auto-brightness=%d\n", displays[i], now);
  }
  // Lid closed with an external display: nothing to set now; next login retries.
  if (!found) printf("display: built-in display not active, skipped\n");
}

// Built-in display resolution: "default" is the mode macOS marks as the
// panel's default ("Default" in Displays), "more-space" the largest HiDPI mode
// ("More Space"). Either at the current refresh rate.
static void displayResolution(NSString *which) {
  BOOL moreSpace = [which isEqual:@"more-space"];
  CGDirectDisplayID displays[16];
  uint32_t count = 0;
  CGGetOnlineDisplayList(16, displays, &count);
  for (uint32_t i = 0; i < count; i++) {
    if (!CGDisplayIsBuiltin(displays[i])) continue;
    CGDisplayModeRef cur = CGDisplayCopyDisplayMode(displays[i]);
    NSDictionary *opts = @{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
    NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(displays[i], (__bridge CFDictionaryRef)opts));
    // The default flag (kDisplayModeDefaultFlag, 0x4) may sit on one refresh
    // rate only; take its size, then the mode of that size at today's rate.
    size_t defW = 0, defH = 0;
    if (!moreSpace)
      for (id m in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)m;
        if (CGDisplayModeGetIOFlags(mode) & 0x4) { defW = CGDisplayModeGetWidth(mode); defH = CGDisplayModeGetHeight(mode); break; }
      }
    CGDisplayModeRef best = NULL;
    for (id m in modes) {
      CGDisplayModeRef mode = (__bridge CGDisplayModeRef)m;
      // HiDPI (2 pixels per point), usable, same refresh rate as now.
      if (!CGDisplayModeIsUsableForDesktopGUI(mode)) continue;
      if (CGDisplayModeGetPixelWidth(mode) != 2 * CGDisplayModeGetWidth(mode)) continue;
      if (CGDisplayModeGetRefreshRate(mode) != CGDisplayModeGetRefreshRate(cur)) continue;
      if (moreSpace) {
        if (!best || CGDisplayModeGetWidth(mode) > CGDisplayModeGetWidth(best)) best = mode;
      } else if (CGDisplayModeGetWidth(mode) == defW && CGDisplayModeGetHeight(mode) == defH) {
        best = mode;
        break;
      }
    }
    const char *label = moreSpace ? "more space" : "default";
    if (!best) { fail([NSString stringWithFormat:@"display: no %s mode found", label]); CGDisplayModeRelease(cur); continue; }
    if (CGDisplayModeGetWidth(cur) == CGDisplayModeGetWidth(best) &&
        CGDisplayModeGetHeight(cur) == CGDisplayModeGetHeight(best) &&
        CGDisplayModeGetPixelWidth(cur) == CGDisplayModeGetPixelWidth(best)) {
      printf("display %u: %s %zux%zu (already)\n", displays[i], label, CGDisplayModeGetWidth(cur), CGDisplayModeGetHeight(cur));
    } else {
      CGDisplayConfigRef cfg;
      CGError e = CGBeginDisplayConfiguration(&cfg);
      if (!e) e = CGConfigureDisplayWithDisplayMode(cfg, displays[i], best, NULL);
      if (!e) e = CGCompleteDisplayConfiguration(cfg, kCGConfigurePermanently);
      if (e) fail([NSString stringWithFormat:@"display: setting %s failed (%d)", label, e]);
      else printf("display %u: %s %zux%zu (set)\n", displays[i], label, CGDisplayModeGetWidth(best), CGDisplayModeGetHeight(best));
    }
    CGDisplayModeRelease(cur);
  }
}

static void continuityCamera(int enable) {
  [AVCaptureDevice class]; // loads AVFCapture
  Class cls = NSClassFromString(@"AVCaptureProprietaryDefaultsSingleton");
  if (!cls) { fail(@"continuity camera: AVCaptureProprietaryDefaultsSingleton not found"); return; }
  id store = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(proprietaryDefaultsSingleton));
  NSString *key = @"global/continuitycapture/enabled-on-mac";
  id now = ((id (*)(id, SEL, id))objc_msgSend)(store, @selector(objectForKey:), key);
  if (!now || [now boolValue] != (enable == 1)) {
    ((void (*)(id, SEL, id, id))objc_msgSend)(store, @selector(setObject:forKey:), enable == 1 ? @YES : @NO, key);
    settle();
    now = ((id (*)(id, SEL, id))objc_msgSend)(store, @selector(objectForKey:), key);
  }
  BOOL on = now ? [now boolValue] : YES; // unset means on (macOS's default)
  printf("continuity camera: enabled=%d\n", on);
  if (on != (enable == 1)) fail(@"continuity camera did not take");
}

static void keyboard(int autoAdjust, float brightness, double idleDim) {
  id cls = instance(@"CoreBrightness", @"KeyboardBrightnessClient");
  if (!cls) return;
  id client = [cls new];
  NSArray *ids = ((id (*)(id, SEL))objc_msgSend)(client, @selector(copyKeyboardBacklightIDs));
  int found = 0;
  for (NSNumber *n in ids) {
    unsigned long long kb = n.unsignedLongLongValue;
    if (!((BOOL (*)(id, SEL, unsigned long long))objc_msgSend)(client, @selector(isKeyboardBuiltIn:), kb)) continue;
    found++;
    if (autoAdjust >= 0)
      ((BOOL (*)(id, SEL, BOOL, unsigned long long))objc_msgSend)(client, @selector(enableAutoBrightness:forKeyboard:), autoAdjust == 1, kb);
    // commit: kept as the keyboard's brightness, not just a momentary fade.
    if (brightness >= 0)
      ((BOOL (*)(id, SEL, float, int, BOOL, unsigned long long))objc_msgSend)(client, @selector(setBrightness:fadeSpeed:commit:forKeyboard:), brightness, 0, YES, kb);
    if (idleDim >= 0)
      ((BOOL (*)(id, SEL, double, unsigned long long))objc_msgSend)(client, @selector(setIdleDimTime:forKeyboard:), idleDim, kb);
    settle();
    printf("keyboard: auto-adjust=%d brightness=%.2f idle-dim=%gs\n",
           ((BOOL (*)(id, SEL, unsigned long long))objc_msgSend)(client, @selector(isAutoBrightnessEnabledForKeyboard:), kb),
           ((float (*)(id, SEL, unsigned long long))objc_msgSend)(client, @selector(brightnessForKeyboard:), kb),
           ((double (*)(id, SEL, unsigned long long))objc_msgSend)(client, @selector(idleDimTimeForKeyboard:), kb));
  }
  if (!found) fail(@"no built-in keyboard backlight");
}

static void nightShift(int mode, float strength) {
  id cls = instance(@"CoreBrightness", @"CBBlueLightClient");
  if (!cls) return;
  id client = [cls new];
  if (mode >= 0 && !((BOOL (*)(id, SEL, int))objc_msgSend)(client, @selector(setMode:), mode))
    fail(@"night shift: setMode failed");
  if (strength >= 0 && !((BOOL (*)(id, SEL, float, BOOL))objc_msgSend)(client, @selector(setStrength:commit:), strength, YES))
    fail(@"night shift: setStrength failed");
  settle();
  BLStatus s = {0};
  float now = -1;
  ((BOOL (*)(id, SEL, BLStatus *))objc_msgSend)(client, @selector(getBlueLightStatus:), &s);
  ((BOOL (*)(id, SEL, float *))objc_msgSend)(client, @selector(getStrength:), &now);
  printf("night shift: mode=%d (0 off, 1 sunset to sunrise) strength=%.2f\n", s.mode, now);
}

static void chargeLimit(long limit) { // 0 = off
  id cls = instance(@"PowerUI", @"PowerUISmartChargeClient");
  if (!cls) return;
  id client = ((id (*)(id, SEL, NSString *))objc_msgSend)([cls alloc], @selector(initWithClientName:), @"nix-macbook");
  NSError *e = nil;
  if (limit == 0) {
    ((BOOL (*)(id, SEL, NSError **))objc_msgSend)(client, @selector(disableMCL:), &e);
  } else {
    // Enable first: enabling resets the limit to its default (80).
    ((BOOL (*)(id, SEL, NSError **))objc_msgSend)(client, @selector(enableMCL:), &e);
    settle();
    if (!e) ((BOOL (*)(id, SEL, long, NSError **))objc_msgSend)(client, @selector(setMCLLimit:error:), limit, &e);
  }
  if (e) fail([NSString stringWithFormat:@"charge limit: %@", e.localizedDescription]);
  settle();
  e = nil;
  long enabled = ((long (*)(id, SEL, NSError **))objc_msgSend)(client, @selector(isMCLCurrentlyEnabled:), &e);
  long now = ((long (*)(id, SEL, NSError **))objc_msgSend)(client, @selector(getMCLLimitWithError:), &e);
  printf("charge limit: enabled=%ld limit=%ld%%\n", enabled, now);
  if (limit && (!enabled || now != limit)) fail(@"charge limit did not take");
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static void finderFavorite(NSString *folder) {
  BOOL isDir = NO;
  if (![[NSFileManager defaultManager] fileExistsAtPath:folder isDirectory:&isDir] || !isDir) {
    printf("finder favorite: %s doesn't exist yet, skipped\n", folder.UTF8String);
    return;
  }
  NSURL *want = [NSURL fileURLWithPath:folder isDirectory:YES].URLByStandardizingPath;
  LSSharedFileListRef list = LSSharedFileListCreate(NULL, kLSSharedFileListFavoriteItems, NULL);
  if (!list) { fail(@"finder favorite: cannot open the sidebar list"); return; }
  UInt32 seed;
  NSArray *items = CFBridgingRelease(LSSharedFileListCopySnapshot(list, &seed));
  for (id it in items) {
    NSURL *url = CFBridgingRelease(LSSharedFileListItemCopyResolvedURL(
        (__bridge LSSharedFileListItemRef)it,
        kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes, NULL));
    if ([url.URLByStandardizingPath.path isEqual:want.path]) {
      printf("finder favorite: %s already there\n", folder.UTF8String);
      CFRelease(list);
      return;
    }
  }
  LSSharedFileListItemRef added = LSSharedFileListInsertItemURL(list, kLSSharedFileListItemLast,
      NULL, NULL, (__bridge CFURLRef)want, NULL, NULL);
  if (added) { CFRelease(added); printf("finder favorite: added %s\n", folder.UTF8String); }
  else fail(@"finder favorite: adding failed");
  CFRelease(list);
}
#pragma clang diagnostic pop

int main(int argc, char **argv) {
  @autoreleasepool {
    int dispAuto = -1, kbAuto = -1, nsMode = -1;
    double kbIdle = -1;
    float kbBright = -1, nsStrength = -1;
    long limit = -1;
    NSString *favorite = nil;
    int contCam = -1;
    NSString *resolution = nil;
    for (int i = 1; i + 1 < argc; i += 2) {
      NSString *k = @(argv[i]), *v = @(argv[i + 1]);
      if ([k isEqual:@"--display-auto"]) dispAuto = v.intValue ? 1 : 0;
      else if ([k isEqual:@"--keyboard-auto"]) kbAuto = v.intValue ? 1 : 0;
      else if ([k isEqual:@"--keyboard-brightness"]) kbBright = v.floatValue;
      else if ([k isEqual:@"--keyboard-idle-dim"]) kbIdle = v.doubleValue;
      else if ([k isEqual:@"--night-shift"]) nsMode = [v isEqual:@"sunset"] ? 1 : 0;
      else if ([k isEqual:@"--night-shift-strength"]) nsStrength = v.floatValue;
      else if ([k isEqual:@"--charge-limit"]) limit = [v isEqual:@"off"] ? 0 : v.integerValue;
      else if ([k isEqual:@"--display-resolution"]) resolution = v;
      else if ([k isEqual:@"--continuity-camera"]) contCam = v.intValue ? 1 : 0;
      else if ([k isEqual:@"--finder-favorite"]) favorite = v.stringByExpandingTildeInPath;
      else { fprintf(stderr, "mac-settings: unknown option %s\n", argv[i]); return 2; }
    }
    if (limit > 0 && (limit < 80 || limit > 100 || limit % 5)) {
      fprintf(stderr, "mac-settings: --charge-limit must be off or 80-100 in steps of 5\n");
      return 2;
    }
    if (dispAuto >= 0) displayAuto(dispAuto);
    if (resolution) displayResolution(resolution);
    if (kbAuto >= 0 || kbBright >= 0 || kbIdle >= 0) keyboard(kbAuto, kbBright, kbIdle);
    if (nsMode >= 0 || nsStrength >= 0) nightShift(nsMode, nsStrength);
    if (limit >= 0) chargeLimit(limit);
    if (favorite) finderFavorite(favorite);
    if (contCam >= 0) continuityCamera(contCam);
  }
  return failures ? 1 : 0;
}
