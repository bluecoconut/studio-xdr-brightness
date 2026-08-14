#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property NSStatusItem *statusItem;
@property NSPopover *popover;
@property NSViewController *popoverController;
@property NSTextField *heroValue;
@property NSTextField *heroUnit;
@property NSTextField *stateLabel;
@property NSTextField *baseValue;
@property NSTextField *factorValue;
@property NSTextField *ambientValue;
@property NSTextField *autoValue;
@property NSTextField *maxValue;
@property NSTextField *updatedValue;
@property NSButton *auroraButton;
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
    NSTextField *nameLabel = Label(name, 11, NSFontWeightRegular);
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
    [row.heightAnchor constraintEqualToConstant:17].active = YES;
    return row;
}

static NSImage *AuroraStatusImage(void) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect bounds) {
        (void)bounds;
        [NSGraphicsContext saveGraphicsState];
        [[NSColor blackColor] setStroke];
        [[NSColor blackColor] setFill];

        NSBezierPath *orbit = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.75, 5.7, 14.5, 6.6)];
        orbit.lineWidth = 1.35;
        orbit.lineCapStyle = NSLineCapStyleRound;
        NSAffineTransform *rotation = [NSAffineTransform transform];
        [rotation translateXBy:9 yBy:9];
        [rotation rotateByDegrees:-22];
        [rotation translateXBy:-9 yBy:-9];
        [orbit transformUsingAffineTransform:rotation];
        [orbit stroke];

        [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(6.05, 6.05, 5.9, 5.9)] fill];
        [NSGraphicsContext restoreGraphicsState];
        return YES;
    }];
    image.template = YES;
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

    self.popoverController = [[NSViewController alloc] init];
    self.popoverController.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 292, 274)];
    NSView *content = self.popoverController.view;
    NSStackView *root = [[NSStackView alloc] init];
    root.orientation = NSUserInterfaceLayoutOrientationVertical;
    root.alignment = NSLayoutAttributeWidth;
    root.spacing = 6;
    root.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:root];
    [NSLayoutConstraint activateConstraints:@[
        [root.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:14],
        [root.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-14],
        [root.topAnchor constraintEqualToAnchor:content.topAnchor constant:13],
        [root.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-12]
    ]];

    NSTextField *title = Label(@"STUDIO DISPLAY XDR", 10, NSFontWeightSemibold);
    title.textColor = NSColor.tertiaryLabelColor;
    title.alignment = NSTextAlignmentLeft;
    [root addArrangedSubview:title];
    [title.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    NSStackView *hero = [[NSStackView alloc] init];
    hero.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    hero.alignment = NSLayoutAttributeBaseline;
    hero.spacing = 5;
    hero.translatesAutoresizingMaskIntoConstraints = NO;
    self.heroValue = Label(@"—", 42, NSFontWeightBold);
    self.heroValue.font = [NSFont monospacedDigitSystemFontOfSize:42 weight:NSFontWeightBold];
    self.heroUnit = Label(@"nits", 13, NSFontWeightMedium);
    self.heroUnit.textColor = NSColor.secondaryLabelColor;
    [hero addArrangedSubview:self.heroValue];
    [hero addArrangedSubview:self.heroUnit];
    [root addArrangedSubview:hero];
    [hero.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.stateLabel = Label(@"Reading display…", 11, NSFontWeightSemibold);
    self.stateLabel.textColor = NSColor.secondaryLabelColor;
    self.stateLabel.alignment = NSTextAlignmentLeft;
    [root addArrangedSubview:self.stateLabel];
    [self.stateLabel.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    NSBox *separator = [[NSBox alloc] init];
    separator.boxType = NSBoxSeparator;
    separator.translatesAutoresizingMaskIntoConstraints = NO;
    [root addArrangedSubview:separator];
    [separator.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.baseValue = Label(@"—", 11, NSFontWeightSemibold);
    self.factorValue = Label(@"—", 11, NSFontWeightSemibold);
    self.maxValue = Label(@"—", 11, NSFontWeightSemibold);
    self.ambientValue = Label(@"—", 11, NSFontWeightSemibold);
    self.autoValue = Label(@"—", 11, NSFontWeightSemibold);
    for (NSTextField *value in @[self.baseValue, self.factorValue, self.maxValue, self.ambientValue, self.autoValue]) {
        value.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightSemibold];
    }
    NSStackView *details = [NSStackView stackViewWithViews:@[
        InfoRow(@"SDR base", self.baseValue),
        InfoRow(@"Aurora factor", self.factorValue),
        InfoRow(@"Aurora ceiling", self.maxValue),
        InfoRow(@"Ambient light", self.ambientValue),
        InfoRow(@"Auto brightness", self.autoValue)
    ]];
    details.orientation = NSUserInterfaceLayoutOrientationVertical;
    details.alignment = NSLayoutAttributeWidth;
    details.spacing = 2;
    details.translatesAutoresizingMaskIntoConstraints = NO;
    [details setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationVertical];
    [root addArrangedSubview:details];
    [details.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.auroraButton = [NSButton buttonWithTitle:@"Enable 1000 nits" target:self action:@selector(toggleAurora:)];
    self.auroraButton.bezelStyle = NSBezelStyleRounded;
    self.auroraButton.controlSize = NSControlSizeRegular;
    self.auroraButton.keyEquivalent = @"\r";
    [root addArrangedSubview:self.auroraButton];
    [self.auroraButton.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;
    [self.auroraButton.heightAnchor constraintEqualToConstant:30].active = YES;

    NSButton *refresh = [NSButton buttonWithTitle:@"" target:self action:@selector(refresh:)];
    refresh.bezelStyle = NSBezelStyleInline;
    refresh.image = [NSImage imageWithSystemSymbolName:@"arrow.clockwise" accessibilityDescription:@"Refresh"];
    refresh.imagePosition = NSImageOnly;
    refresh.toolTip = @"Refresh now";
    NSView *refreshSpacer = [[NSView alloc] init];
    refreshSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    [refreshSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSButton *quit = [NSButton buttonWithTitle:@"Quit" target:self action:@selector(quit:)];
    quit.bezelStyle = NSBezelStyleInline;
    self.updatedValue = Label(@"", 9, NSFontWeightRegular);
    self.updatedValue.textColor = NSColor.tertiaryLabelColor;
    NSStackView *refreshRow = [NSStackView stackViewWithViews:@[refresh, self.updatedValue, refreshSpacer, quit]];
    refreshRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    refreshRow.alignment = NSLayoutAttributeCenterY;
    refreshRow.translatesAutoresizingMaskIntoConstraints = NO;
    [root addArrangedSubview:refreshRow];
    [refreshRow.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

    self.popover = [[NSPopover alloc] init];
    self.popover.behavior = NSPopoverBehaviorTransient;
    self.popover.animates = NO;
    self.popover.contentSize = NSMakeSize(292, 274);
    self.popover.contentViewController = self.popoverController;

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
    button.image = AuroraStatusImage();
    button.toolTip = @"Studio XDR Brightness";
    button.target = self;
    button.action = @selector(togglePopover:);
}

- (void)removeStatusItem {
    if (!self.statusItem) return;
    [self.popover close];
    [[NSStatusBar systemStatusBar] removeStatusItem:self.statusItem];
    self.statusItem = nil;
}

- (void)togglePopover:(id)sender {
    (void)sender;
    if (self.popover.shown) {
        [self.popover close];
        return;
    }
    NSStatusBarButton *button = self.statusItem.button;
    if (button) [self.popover showRelativeToRect:button.bounds ofView:button preferredEdge:NSRectEdgeMinY];
    dispatch_async(dispatch_get_main_queue(), ^{ [self refresh:nil]; });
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

- (void)enableMaximum:(id)sender {
    void *ds = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    int (*setBrightness)(unsigned int, float) = dlsym(ds, "DisplayServicesSetBrightness");
    if (!setBrightness || setBrightness(self.displayID, 1.0f) != 0) {
        [self showError:@"Couldn’t set the SDR base brightness."];
        return;
    }
    double normalMax = [self numberProperty:kDisplayBrightnessMax];
    double auroraMax = [self numberProperty:kDisplayNitsMaxAurora];
    float factor = (float)(auroraMax / normalMax);
    if (normalMax <= 0 || auroraMax <= 0 || factor < 1 || factor > 2 || ![self setAuroraFactor:factor]) {
        [self showError:@"The display rejected the Aurora maximum."];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self refresh:nil]; });
}

- (void)resetNormal:(id)sender {
    if (![self setAuroraFactor:1.0f]) {
        [self showError:@"The display rejected the Aurora reset."];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 700 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [self refresh:nil]; });
}

- (void)toggleAurora:(id)sender {
    double factor = [self numberProperty:kAuroraFactor];
    if (factor > 1.001) [self resetNormal:sender];
    else [self enableMaximum:sender];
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
        self.auroraButton.enabled = NO;
        return;
    }
    [self ensureStatusItem];
    double physical = [self numberProperty:kNitsPhysical];
    double base = [self numberProperty:kDisplayNitsKey];
    double factor = [self numberProperty:kAuroraFactor];
    double maximum = [self numberProperty:kDisplayNitsMaxAurora];
    double normalMaximum = [self numberProperty:kDisplayBrightnessMax];
    double lux = [self numberProperty:kAggregatedLux];
    double autoBrightness = [self numberProperty:kDisplayBrightnessAuto];

    self.heroValue.stringValue = physical >= 0 ? [NSString stringWithFormat:@"%.0f", physical] : @"—";
    self.baseValue.stringValue = base >= 0 ? [NSString stringWithFormat:@"%.0f nits", base] : @"Unavailable";
    self.factorValue.stringValue = factor >= 0 ? [NSString stringWithFormat:@"%.6g×", factor] : @"Unavailable";
    self.maxValue.stringValue = maximum >= 0 ? [NSString stringWithFormat:@"%.0f nits", maximum] : @"Unavailable";
    self.ambientValue.stringValue = lux >= 0 ? [NSString stringWithFormat:@"%.0f lux", lux] : @"Unavailable";
    self.autoValue.stringValue = autoBrightness > 0.5 ? @"On" : (autoBrightness >= 0 ? @"Off" : @"Unavailable");
    BOOL maxed = maximum > 0 && physical >= maximum - 2 && factor > 1.01;
    self.stateLabel.stringValue = maxed ? @"Aurora maximum" : (factor > 1.01 ? @"Aurora partially active" : @"Aurora off");
    self.stateLabel.textColor = maxed ? NSColor.systemGreenColor : NSColor.secondaryLabelColor;
    self.auroraButton.title = factor > 1.001 && normalMaximum > 0
        ? [NSString stringWithFormat:@"Return to %.0f nits", normalMaximum]
        : (maximum > 0 ? [NSString stringWithFormat:@"Enable %.0f nits", maximum] : @"Enable Aurora");
    self.auroraButton.enabled = factor >= 0 && maximum > 0;
    self.updatedValue.stringValue = [NSString stringWithFormat:@"Live · %@", [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]];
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
