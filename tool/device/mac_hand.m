// Presses both buttons of a mouse near the corner of the window, where nothing is, through the application as AppKit
// does it for a real mouse. Says which of these presses never came to the controller of Flutter. Then it clicks twice at
// the top of the page, again and again, and says whether the window fills the screen each time. Loaded by
// tool/test_mac_mouse.sh into the built app.
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>

static const double kUntilThereIsAWindow = 3;
static const NSPoint kNearTheCorner = {30, 30};
static const NSRect kSmall = {{160, 120}, {800, 500}};
static const CGFloat kBelowTheBar = 20;
// Flutter crashed in about every third of them on macOS 27.
static const int kTimes = 12;
static const double kUntilItIsSmall = 0.6;
static const double kUntilItFills = 1.2;

static void notePresses(NSString *name, NSMutableSet *arrived) {
  Class controller = NSClassFromString(@"FlutterViewController");
  Method method = class_getInstanceMethod(controller, NSSelectorFromString(name));
  void (*original)(id, SEL, id) = (void *)method_getImplementation(method);
  method_setImplementation(method, imp_implementationWithBlock(^(id me, NSEvent *event) {
                             [arrived addObject:name];
                             original(me, NSSelectorFromString(name), event);
                           }));
}

static void press(NSEventType type, NSWindow *window, NSPoint place, NSInteger count) {
  [NSApp sendEvent:[NSEvent mouseEventWithType:type
                                      location:place
                                 modifierFlags:0
                                     timestamp:NSProcessInfo.processInfo.systemUptime
                                  windowNumber:window.windowNumber
                                       context:nil
                                   eventNumber:0
                                    clickCount:count
                                      pressure:1]];
}

static void after(double seconds, dispatch_block_t work) {
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), work);
}

static void fill(NSWindow *window, int times) {
  if (times == 0) {
    puts("The window fills the screen");
    exit(0);
  }
  [window setFrame:kSmall display:YES];
  after(kUntilItIsSmall, ^{
    NSPoint top = {NSMidX(window.contentLayoutRect), NSMaxY(window.contentLayoutRect) - kBelowTheBar};
    for (NSInteger count = 1; count <= 2; count++) {
      press(NSEventTypeLeftMouseDown, window, top, count);
      press(NSEventTypeLeftMouseUp, window, top, count);
    }
    after(kUntilItFills, ^{
      if (NSWidth(window.frame) < NSWidth(window.screen.visibleFrame)) {
        printf("After two clicks at the top the window is %s\n", NSStringFromRect(window.frame).UTF8String);
        exit(0);
      }
      fill(window, times - 1);
    });
  });
}

__attribute__((constructor)) static void start(void) {
  // What was said before a crash counts too.
  setvbuf(stdout, NULL, _IOLBF, 0);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kUntilThereIsAWindow * NSEC_PER_SEC)),
                 dispatch_get_main_queue(), ^{
                   NSUInteger ours = [NSApp.windows indexOfObjectPassingTest:^(NSWindow *one, NSUInteger _, BOOL *__) {
                     return [one.className containsString:@"MainWindow"];
                   }];
                   if (ours == NSNotFound) {
                     puts("There is no window");
                     exit(0);
                   }
                   NSArray *names = @[ @"mouseDown:", @"mouseUp:", @"rightMouseDown:", @"rightMouseUp:" ];
                   NSEventType types[] = {NSEventTypeLeftMouseDown, NSEventTypeLeftMouseUp, NSEventTypeRightMouseDown,
                                          NSEventTypeRightMouseUp};
                   NSMutableSet *arrived = [NSMutableSet set];
                   for (NSUInteger i = 0; i < names.count; i++) {
                     notePresses(names[i], arrived);
                     press(types[i], NSApp.windows[ours], kNearTheCorner, 1);
                   }
                   for (NSString *name in names) {
                     if (![arrived containsObject:name]) printf("Flutter never got %s\n", name.UTF8String);
                   }
                   if (arrived.count == names.count) puts("Clicks arrive");
                   fill(NSApp.windows[ours], kTimes);
                 });
}
