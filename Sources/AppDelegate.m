#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ServiceManagement/ServiceManagement.h>
#import <dlfcn.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property NSStatusItem *statusItem;
@property NSMenu *statusMenu;
@property NSTextField *heroValue;
@property NSTextField *stateLabel;
@property NSTextField *factorValue;
@property NSTextField *ambientValue;
@property NSTextField *autoValue;
@property NSSwitch *auroraSwitch;
@property NSMenuItem *maximumItem;
@property NSWindow *settingsWindow;
@property NSSwitch *launchSwitch;
@property NSPopUpButton *visibilityPopUp;
@property NSTextField *loginStatusLabel;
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
static NSString * const kDisplayNitsMaxAurora = @"DisplayNitsMaxAurora";
static NSString * const kNitsPhysical = @"NitsPhysical";
static NSString * const kAggregatedLux = @"AggregatedLux";
static NSString * const kVisibilityModeKey = @"StatusItemVisibility";

typedef NS_ENUM(NSInteger, StatusItemVisibility) {
    StatusItemVisibilityHideAlways = 0,
    StatusItemVisibilityShowAlways = 1,
    StatusItemVisibilityWhenConnected = 2,
};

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

    [[NSUserDefaults standardUserDefaults] registerDefaults:@{kVisibilityModeKey: @(StatusItemVisibilityWhenConnected)}];

    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 248, 127)];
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

    self.factorValue = Label(@"—", 12, NSFontWeightSemibold);
    self.ambientValue = Label(@"—", 12, NSFontWeightSemibold);
    self.autoValue = Label(@"—", 12, NSFontWeightSemibold);
    NSStackView *details = [NSStackView stackViewWithViews:@[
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

    NSMenuItem *settingsItem = [[NSMenuItem alloc] initWithTitle:@"Settings…" action:@selector(showSettings:) keyEquivalent:@","];
    settingsItem.target = self;
    settingsItem.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [self.statusMenu addItem:settingsItem];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit" action:@selector(quit:) keyEquivalent:@"q"];
    quitItem.target = self;
    quitItem.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [self.statusMenu addItem:quitItem];

    [self refresh:nil];
    self.timer = [NSTimer timerWithTimeInterval:1.0 target:self selector:@selector(refresh:) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    (void)sender;
    if (!flag) [self showSettings:nil];
    return YES;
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

- (StatusItemVisibility)statusItemVisibility {
    return (StatusItemVisibility)[[NSUserDefaults standardUserDefaults] integerForKey:kVisibilityModeKey];
}

- (void)updateLoginItemControls {
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    self.launchSwitch.state = status == SMAppServiceStatusEnabled
        ? NSControlStateValueOn
        : NSControlStateValueOff;
    self.loginStatusLabel.stringValue = status == SMAppServiceStatusRequiresApproval
        ? @"Approval required in System Settings › Login Items"
        : @"Opens quietly when you sign in";
    self.loginStatusLabel.textColor = status == SMAppServiceStatusRequiresApproval
        ? NSColor.systemOrangeColor
        : NSColor.secondaryLabelColor;
}

- (void)showSettings:(id)sender {
    (void)sender;
    if (!self.settingsWindow) {
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 390, 160)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
            backing:NSBackingStoreBuffered
            defer:NO];
        window.title = @"Studio XDR Brightness Settings";
        window.releasedWhenClosed = NO;

        NSView *content = window.contentView;
        NSStackView *root = [[NSStackView alloc] init];
        root.orientation = NSUserInterfaceLayoutOrientationVertical;
        root.alignment = NSLayoutAttributeWidth;
        root.spacing = 14;
        root.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:root];
        [NSLayoutConstraint activateConstraints:@[
            [root.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:20],
            [root.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-20],
            [root.topAnchor constraintEqualToAnchor:content.topAnchor constant:20]
        ]];

        NSTextField *launchTitle = Label(@"Launch at Login", 13, NSFontWeightMedium);
        self.launchSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
        self.launchSwitch.controlSize = NSControlSizeSmall;
        self.launchSwitch.target = self;
        self.launchSwitch.action = @selector(toggleLaunchAtLogin:);
        NSView *launchSpacer = [[NSView alloc] init];
        [launchSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        NSStackView *launchRow = [NSStackView stackViewWithViews:@[launchTitle, launchSpacer, self.launchSwitch]];
        launchRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        launchRow.alignment = NSLayoutAttributeCenterY;

        self.loginStatusLabel = Label(@"Opens quietly when you sign in", 11, NSFontWeightRegular);
        self.loginStatusLabel.textColor = NSColor.secondaryLabelColor;
        self.loginStatusLabel.alignment = NSTextAlignmentLeft;
        NSStackView *launchGroup = [NSStackView stackViewWithViews:@[launchRow, self.loginStatusLabel]];
        launchGroup.orientation = NSUserInterfaceLayoutOrientationVertical;
        launchGroup.alignment = NSLayoutAttributeWidth;
        launchGroup.spacing = 3;
        [root addArrangedSubview:launchGroup];
        [launchGroup.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;
        [self.loginStatusLabel.widthAnchor constraintEqualToAnchor:launchGroup.widthAnchor].active = YES;

        NSTextField *visibilityTitle = Label(@"Menu Bar Icon", 13, NSFontWeightMedium);
        self.visibilityPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
        [self.visibilityPopUp addItemsWithTitles:@[@"Hide Always", @"Show Always", @"Show When Display Is Connected"]];
        self.visibilityPopUp.controlSize = NSControlSizeSmall;
        self.visibilityPopUp.target = self;
        self.visibilityPopUp.action = @selector(changeVisibility:);
        NSView *visibilitySpacer = [[NSView alloc] init];
        [visibilitySpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        NSStackView *visibilityRow = [NSStackView stackViewWithViews:@[visibilityTitle, visibilitySpacer, self.visibilityPopUp]];
        visibilityRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
        visibilityRow.alignment = NSLayoutAttributeCenterY;
        [root addArrangedSubview:visibilityRow];
        [visibilityRow.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

        NSTextField *visibilityHelp = Label(@"Reopen the app from Finder to access Settings when the icon is hidden.", 11, NSFontWeightRegular);
        visibilityHelp.textColor = NSColor.secondaryLabelColor;
        visibilityHelp.maximumNumberOfLines = 2;
        [root addArrangedSubview:visibilityHelp];
        [visibilityHelp.widthAnchor constraintEqualToAnchor:root.widthAnchor].active = YES;

        self.settingsWindow = window;
    }

    [self.visibilityPopUp selectItemAtIndex:[self statusItemVisibility]];
    [self updateLoginItemControls];
    [self.settingsWindow center];
    [self.settingsWindow makeKeyAndOrderFront:nil];
    [NSApp activate];
}

- (void)toggleLaunchAtLogin:(id)sender {
    (void)sender;
    NSError *error = nil;
    BOOL enable = self.launchSwitch.state == NSControlStateValueOn;
    BOOL succeeded = enable
        ? [SMAppService.mainAppService registerAndReturnError:&error]
        : [SMAppService.mainAppService unregisterAndReturnError:&error];
    if (!succeeded) {
        [self updateLoginItemControls];
        [self showError:error.localizedDescription ?: @"Couldn’t update Launch at Login."];
        return;
    }
    [self updateLoginItemControls];
}

- (void)changeVisibility:(id)sender {
    (void)sender;
    [[NSUserDefaults standardUserDefaults] setInteger:self.visibilityPopUp.indexOfSelectedItem forKey:kVisibilityModeKey];
    [self refresh:nil];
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
    BOOL connected = self.displayID != 0;
    StatusItemVisibility visibility = [self statusItemVisibility];
    BOOL shouldShow = visibility == StatusItemVisibilityShowAlways ||
        (visibility == StatusItemVisibilityWhenConnected && connected);
    if (shouldShow) [self ensureStatusItem];
    else [self removeStatusItem];

    if (!self.displayID) {
        self.heroValue.stringValue = @"No display";
        self.stateLabel.stringValue = @"Studio Display XDR not connected";
        self.stateLabel.textColor = NSColor.systemRedColor;
        self.factorValue.stringValue = @"Unavailable";
        self.ambientValue.stringValue = @"Unavailable";
        self.autoValue.stringValue = @"Unavailable";
        self.auroraSwitch.enabled = NO;
        self.maximumItem.enabled = NO;
        self.statusItem.button.image = BrightnessBurstImage(NO);
        self.statusItem.button.toolTip = @"Studio Display XDR not connected";
        return;
    }
    double physical = [self numberProperty:kNitsPhysical];
    double factor = [self numberProperty:kAuroraFactor];
    double normalMaximum = [self numberProperty:kDisplayBrightnessMax];
    double maximum = [self numberProperty:kDisplayNitsMaxAurora];
    double lux = [self numberProperty:kAggregatedLux];
    double autoBrightness = [self numberProperty:kDisplayBrightnessAuto];

    self.heroValue.stringValue = physical >= 0 ? [NSString stringWithFormat:@"%.0f nits", physical] : @"— nits";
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
