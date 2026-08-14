#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property NSStatusItem *statusItem;
@property NSMenu *statusMenu;
@property NSTextField *heroValue;
@property NSTextField *stateLabel;
@property NSTextField *baseValue;
@property NSTextField *factorValue;
@property NSTextField *ambientValue;
@property NSTextField *autoValue;
@property NSSwitch *auroraSwitch;
@property NSMenuItem *maximumItem;
@property NSTimer *timer;
@property id displayClient;
@property CGDirectDisplayID displayID;
@end

@interface AppDelegate ()
- (CGDirectDisplayID)findCompatibleDisplay;
- (id)copyProperty:(NSString *)key forDisplay:(CGDirectDisplayID)displayID;
- (double)numberProperty:(NSString *)key forDisplay:(CGDirectDisplayID)displayID;
@end

@implementation AppDelegate

static NSString * const kAuroraFactor = @"AuroraFactor";
static NSString * const kAuroraFactorWithFade = @"AuroraFactorWithFade";
static NSString * const kDisplayBrightnessAuto = @"DisplayBrightnessAuto";
static NSString * const kDisplayBrightnessMax = @"DisplayBrightnessMax";
static NSString * const kDisplayNitsKey = @"DisplayNitsKey";
static NSString * const kDisplayNitsMaxAurora = @"DisplayNitsMaxAurora";
static NSString * const kNitsPhysical = @"NitsPhysical";
static NSString * const kAggregatedLux = @"AggregatedLux";

static NSTextField *Label(NSString *text, CGFloat size, NSFontWeight weight) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = NSColor.labelColor;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

static NSStackView *InfoRow(NSString *name, NSTextField *value) {
    NSTextField *nameLabel = Label(name, 12, NSFontWeightRegular);
    nameLabel.textColor = NSColor.secondaryLabelColor;
    NSView *spacer = [[NSView alloc] init];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [spacer setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView *row = [NSStackView stackViewWithViews:@[nameLabel, spacer, value]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 8;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.heightAnchor constraintEqualToConstant:18].active = YES;
    return row;
}

static NSImage *BrightnessBurstImage(BOOL active) {
    static NSImage *offImage = nil;
    static NSImage *onImage = nil;
    if (active && onImage) return onImage;
    if (!active && offImage) return offImage;

    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect bounds) {
        (void)bounds;
        [[NSColor blackColor] setFill];
        NSBezierPath *burst = [[NSBezierPath alloc] init];
        for (NSInteger point = 0; point < 16; point++) {
            CGFloat angle = -M_PI_2 + point * (M_PI / 8.0);
            CGFloat radius;
            if (point % 2 == 0) {
                NSInteger ray = point / 2;
                radius = ray % 2 == 0 ? 8.0 : 6.0;
            } else {
                radius = 3.8;
            }
            NSPoint vertex = NSMakePoint(9 + cos(angle) * radius, 9 + sin(angle) * radius);
            if (point == 0) [burst moveToPoint:vertex];
            else [burst lineToPoint:vertex];
        }
        [burst closePath];
        [burst appendBezierPathWithOvalInRect:NSMakeRect(6.35, 6.35, 5.3, 5.3)];
        burst.windingRule = NSWindingRuleEvenOdd;
        [burst fill];
        if (active) {
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(7.8, 7.8, 2.4, 2.4)] fill];
        }
        return YES;
    }];
    image.template = YES;
    if (active) onImage = image;
    else offImage = image;
    return image;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY | RTLD_LOCAL);
    dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY | RTLD_LOCAL);
    Class cls = objc_getClass("DisplayServicesClient");
    id (*sendId)(id, SEL) = (void *)objc_msgSend;
    self.displayClient = sendId(sendId((id)cls, sel_registerName("alloc")), sel_registerName("init"));
    self.displayID = [self findCompatibleDisplay];

    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 248, 148)];
    NSStackView *root = [[NSStackView alloc] init];
    root.orientation = NSUserInterfaceLayoutOrientationVertical;
    root.alignment = NSLayoutAttributeWidth;
    root.spacing = 5;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:root];
    [NSLayoutConstraint activateConstraints:@[
        [root.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:10],
        [root.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-10],
        [root.topAnchor constraintEqualToAnchor:content.topAnchor constant:9],
        [root.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-8]
    ]];

    self.heroValue = Label(@"— nits", 20, NSFontWeightSemibold);
    NSView *headerSpacer = [[NSView alloc] init];
    headerSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    [headerSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.auroraSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    self.auroraSwitch.target = self;
    self.auroraSwitch.action = @selector(toggleAurora:);
    self.auroraSwitch.controlSize = NSControlSizeSmall;
    self.auroraSwitch.toolTip = @"Toggle Aurora boost without changing the brightness slider";
    NSStackView *header = [NSStackView stackViewWithViews:@[self.heroValue, headerSpacer, self.auroraSwitch]];
    header.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    header.alignment = NSLayoutAttributeCenterY;
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [root addArrangedSubview:header];
    [header.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.stateLabel = Label(@"Reading display…", 11, NSFontWeightRegular);
    self.stateLabel.textColor = NSColor.secondaryLabelColor;
    self.stateLabel.alignment = NSTextAlignmentLeft;
    [root addArrangedSubview:self.stateLabel];
    [self.stateLabel.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    NSBox *separator = [[NSBox alloc] init];
    separator.boxType = NSBoxSeparator;
    separator.translatesAutoresizingMaskIntoConstraints = NO;
    [root addArrangedSubview:separator];
    [separator.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.baseValue = Label(@"—", 12, NSFontWeightSemibold);
    self.factorValue = Label(@"—", 12, NSFontWeightSemibold);
    self.ambientValue = Label(@"—", 12, NSFontWeightSemibold);
    self.autoValue = Label(@"—", 12, NSFontWeightSemibold);
    NSStackView *details = [NSStackView stackViewWithViews:@[
        InfoRow(@"SDR base", self.baseValue),
        InfoRow(@"Aurora factor", self.factorValue),
        InfoRow(@"Ambient light", self.ambientValue),
        InfoRow(@"Auto brightness", self.autoValue)
    ]];
    details.orientation = NSUserInterfaceLayoutOrientationVertical;
    details.alignment = NSLayoutAttributeWidth;
    details.spacing = 1;
    details.translatesAutoresizingMaskIntoConstraints = NO;
    [details setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    [root addArrangedSubview:details];
    [details.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.statusMenu = [[NSMenu alloc] initWithTitle:@""];
    self.statusMenu.autoenablesItems = NO;
    NSMenuItem *contentItem = [[NSMenuItem alloc] initWithTitle:@"" action:nil keyEquivalent:@""];
    contentItem.view = content;
    [self.statusMenu addItem:contentItem];
    [self.statusMenu addItem:NSMenuItem.separatorItem];

    self.maximumItem = [[NSMenuItem alloc] initWithTitle:@"Set to 1000 nits" action:@selector(enableMaximum:) keyEquivalent:@""];
    self.maximumItem.target = self;
    [self.statusMenu addItem:self.maximumItem];
    [self.statusMenu addItem:NSMenuItem.separatorItem];

    NSMenuItem *refreshItem = [[NSMenuItem alloc] initWithTitle:@"Refresh" action:@selector(refresh:) keyEquivalent:@"r"];
    refreshItem.target = self;
    refreshItem.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    refreshItem.image = [NSImage imageWithSystemSymbolName:@"arrow.clockwise" accessibilityDescription:@"Refresh"];
    [self.statusMenu addItem:refreshItem];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit" action:@selector(quit:) keyEquivalent:@"q"];
    quitItem.target = self;
    quitItem.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [self.statusMenu addItem:quitItem];

    [self refresh:nil];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(refresh:) userInfo:nil repeats:YES];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [self.timer invalidate];
    if (self.statusItem) [[NSStatusBar systemStatusBar] removeStatusItem:self.statusItem];
}

- (void)ensureStatusItem {
    if (self.statusItem) return;
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];
    NSStatusBarButton *button = self.statusItem.button;
    button.image = BrightnessBurstImage(NO);
    button.toolTip = @"Studio XDR Brightness";
    self.statusItem.menu = self.statusMenu;
}

- (void)removeStatusItem {
    if (!self.statusItem) return;
    [self.statusMenu cancelTracking];
    self.statusItem.menu = nil;
    [[NSStatusBar systemStatusBar] removeStatusItem:self.statusItem];
    self.statusItem = nil;
}

- (void)quit:(id)sender {
    (void)sender;
    [NSApp terminate:nil];
}

- (CGDirectDisplayID)findCompatibleDisplay {
    CGDirectDisplayID displays[32];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(32, displays, &count) != kCGErrorSuccess) return 0;

    // Prefer the main compatible external display. If it is not compatible,
    // use the first other external display that advertises Aurora luminance.
    for (int pass = 0; pass < 2; pass++) {
        for (uint32_t i = 0; i < count; i++) {
            CGDirectDisplayID candidate = displays[i];
            if (CGDisplayIsBuiltin(candidate)) continue;
            BOOL isMain = CGDisplayIsMain(candidate);
            if ((pass == 0 && !isMain) || (pass == 1 && isMain)) continue;
            if ([self numberProperty:kDisplayNitsMaxAurora forDisplay:candidate] > 0) return candidate;
        }
    }
    return 0;
}

- (id)copyProperty:(NSString *)key forDisplay:(CGDirectDisplayID)displayID {
    if (!self.displayClient || !displayID) return nil;
    id (*send)(id, SEL, id, unsigned long long) = (void *)objc_msgSend;
    return send(self.displayClient, sel_registerName("copyPropertyForKey:andDisplay:"), key, displayID);
}

- (id)copyProperty:(NSString *)key {
    return [self copyProperty:key forDisplay:self.displayID];
}

- (double)numberProperty:(NSString *)key forDisplay:(CGDirectDisplayID)displayID {
    id value = [self copyProperty:key forDisplay:displayID];
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : -1.0;
}

- (double)numberProperty:(NSString *)key {
    id value = [self copyProperty:key];
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : -1.0;
}

- (BOOL)setProperty:(NSString *)key value:(id)value {
    if (!self.displayClient || !self.displayID) return NO;
    BOOL (*send)(id, SEL, id, id, unsigned long long) = (void *)objc_msgSend;
    return send(self.displayClient, sel_registerName("setProperty:withKey:andDisplay:"), value, key, self.displayID);
}

- (BOOL)setAuroraFactor:(float)factor {
    NSDictionary *payload = @{kAuroraFactor: @(factor), @"AuroraFadePeriod": @0.5f};
    return [self setProperty:kAuroraFactorWithFade value:payload];
}

- (BOOL)setAuroraBoostEnabled:(BOOL)enabled {
    if (!enabled) return [self setAuroraFactor:1.0f];

    double normalMax = [self numberProperty:kDisplayBrightnessMax];
    double auroraMax = [self numberProperty:kDisplayNitsMaxAurora];
    if (normalMax <= 0 || auroraMax <= 0) return NO;
    float factor = (float)(auroraMax / normalMax);
    if (factor < 1 || factor > 2) return NO;
    return [self setAuroraFactor:factor];
}

- (void)enableMaximum:(id)sender {
    void *ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    int (*setBrightness)(unsigned int, float) = dlsym(ds, "DisplayServicesSetBrightness");
    if (!setBrightness || setBrightness(self.displayID, 1.0f) != 0) {
        [self showError:@"Couldn’t set the SDR base brightness."];
        return;
    }
    if (![self setAuroraBoostEnabled:YES]) {
        [self showError:@"The display rejected the Aurora maximum."];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self refresh:nil]; });
}

- (void)toggleAurora:(id)sender {
    (void)sender;
    BOOL enabled = self.auroraSwitch.state == NSControlStateValueOn;
    if (![self setAuroraBoostEnabled:enabled]) {
        [self showError:enabled
            ? @"The display rejected the Aurora boost."
            : @"The display rejected the normal Aurora value."];
        [self refresh:nil];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self refresh:nil]; });
}

- (void)refresh:(id)sender {
    (void)sender;
    if (!self.displayID || !CGDisplayIsOnline(self.displayID) ||
        [self numberProperty:kDisplayNitsMaxAurora] <= 0) {
        self.displayID = [self findCompatibleDisplay];
    }
    if (!self.displayID) {
        [self removeStatusItem];
        self.heroValue.stringValue = @"—";
        self.stateLabel.stringValue = @"Compatible Studio Display XDR not found";
        self.stateLabel.textColor = NSColor.systemRedColor;
        self.auroraSwitch.enabled = NO;
        self.maximumItem.enabled = NO;
        return;
    }
    [self ensureStatusItem];
    double physical = [self numberProperty:kNitsPhysical];
    double base = [self numberProperty:kDisplayNitsKey];
    double factor = [self numberProperty:kAuroraFactor];
    double normalMaximum = [self numberProperty:kDisplayBrightnessMax];
    double maximum = [self numberProperty:kDisplayNitsMaxAurora];
    double lux = [self numberProperty:kAggregatedLux];
    double autoBrightness = [self numberProperty:kDisplayBrightnessAuto];

    self.heroValue.stringValue = physical >= 0 ? [NSString stringWithFormat:@"%.0f nits", physical] : @"— nits";
    self.baseValue.stringValue = base >= 0 ? [NSString stringWithFormat:@"%.0f nits", base] : @"Unavailable";
    self.factorValue.stringValue = factor >= 0 ? [NSString stringWithFormat:@"%.6g×", factor] : @"Unavailable";
    self.ambientValue.stringValue = lux >= 0 ? [NSString stringWithFormat:@"%.0f lux", lux] : @"Unavailable";
    self.autoValue.stringValue = autoBrightness > 0.5 ? @"On" : (autoBrightness >= 0 ? @"Off" : @"Unavailable");
    BOOL boosted = factor > 1.001;
    BOOL maxed = maximum > 0 && physical >= maximum - 2 && boosted;
    double activeMaximum = boosted ? maximum : normalMaximum;
    NSString *ceiling = activeMaximum > 0 ? [NSString stringWithFormat:@"%.0f-nit ceiling", activeMaximum] : @"ceiling unavailable";
    self.stateLabel.stringValue = maxed
        ? [NSString stringWithFormat:@"Boosted · %@", ceiling]
        : (boosted
            ? [NSString stringWithFormat:@"Boosted %.3g× · %@", factor, ceiling]
            : [NSString stringWithFormat:@"Normal behavior · %@", ceiling]);
    self.stateLabel.textColor = maxed ? NSColor.systemGreenColor : NSColor.secondaryLabelColor;
    self.auroraSwitch.state = boosted ? NSControlStateValueOn : NSControlStateValueOff;
    self.auroraSwitch.enabled = factor >= 0 && maximum > 0;
    self.maximumItem.enabled = maximum > 0;
    self.statusItem.button.image = BrightnessBurstImage(boosted);
    self.statusItem.button.toolTip = physical >= 0
        ? [NSString stringWithFormat:@"Studio XDR · %.0f nits", physical]
        : @"Studio XDR Brightness";
}

- (void)showError:(NSString *)message {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Studio XDR Brightness";
    alert.informativeText = message;
    [alert runModal];
}
@end

int main(int argc, const char *argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        AppDelegate *delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
