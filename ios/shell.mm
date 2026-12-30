// The iPhone app around the game: its log, the start screen, and the game's surroundings (folders, settings, hints).
//
// SDL owns the app (its delegate calls main below, through SDL_main.h). main shows the start screen on a window of its
// own over SDL's launch window, in a nested run loop. Start closes it and calls PiratesMain (linux/winshim/main.cpp),
// which keeps the main thread until the game is quit. Everything is worked with the controller, read on every frame;
// a tap on a row does the same, for a phone whose controller is not in yet. The game itself takes no touches.
#import <GameController/GameController.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

#include <mach/mach.h>
#include <os/proc.h>
#include <pthread.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <string>

#include <SDL3/SDL_hints.h>
#include <SDL3/SDL_main.h>

#include "setup.h"
#include "start_menu.h"

extern "C" int PiratesMain(int argc, char** argv);
extern "C" void PiratesHapticsRumble(float strong, float light);

namespace fs = std::filesystem;
using namespace pirates_setup;

static fs::path g_docs;
static fs::path g_running;       // says that a session is on and what it was doing; removed at a clean end
static std::string g_last_end;   // that note of a session which did not end cleanly
static bool g_playing;

static NSString* ns(const std::string& s) { return [NSString stringWithUTF8String:s.c_str()] ?: @"?"; }
static fs::path config_file() { return g_docs / "Config.ini"; }

// ---- The log and what iOS says
static void memory_now(double* used, double* left) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    *used = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS ? info.phys_footprint / 1048576.0 : 0;
    *left = os_proc_available_memory() / 1048576.0;
}
static void note_running(const std::string& text) {
    if (g_playing) write_file(g_running, text);
}
static void open_log() {
    std::error_code ec;
    fs::rename(g_docs / "log.txt", g_docs / "log-before.txt", ec);
    std::freopen((g_docs / "log.txt").c_str(), "w", stderr);
    setvbuf(stderr, nullptr, _IOLBF, 0);
    dup2(STDERR_FILENO, STDOUT_FILENO);
    NSDictionary* info = NSBundle.mainBundle.infoDictionary;
    UIDevice* device = UIDevice.currentDevice;
    std::fprintf(stderr, "[app] Pirates for iPhone, build %s (%s), iOS %s, %s\n", [info[@"CFBundleVersion"] UTF8String] ?: "?",
                 [info[@"PiratesCommit"] UTF8String] ?: "?", device.systemVersion.UTF8String,
                 [NSDateFormatter localizedStringFromDate:NSDate.date dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle].UTF8String);
    std::fprintf(stderr, "[app] main thread stack %zu KB\n", pthread_get_stacksize_np(pthread_self()) / 1024);
    g_last_end = trim(read_file(g_running));
    fs::remove(g_running, ec);
    if (!g_last_end.empty()) std::fprintf(stderr, "[app] THE SESSION BEFORE DID NOT END BY QUIT. Its last note: %s\n", g_last_end.c_str());

    NSNotificationCenter* center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(NSNotification*) {
        double used, left;
        memory_now(&used, &left);
        std::fprintf(stderr, "[mem] iOS MEMORY WARNING: app %.0f MB, iOS allows %.0f MB more\n", used, left);
        note_running("iOS warned about memory");
    }];
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification*) {
        note_running("in the background, where iOS may end an app at any time (not a fault)");
    }];
    [center addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification*) {
        note_running("playing");
    }];
    [center addObserverForName:UIApplicationWillTerminateNotification object:nil queue:nil usingBlock:^(NSNotification*) {
        std::error_code e;
        fs::remove(g_running, e);
    }];
    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), 30 * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{
        double used, left;
        memory_now(&used, &left);
        std::fprintf(stderr, "[mem] app %.0f MB, iOS allows %.0f MB more, heat %d\n", used, left, (int)NSProcessInfo.processInfo.thermalState);
    });
    dispatch_resume(timer);
}

// ---- The start screen
// Controller presses go to GameController only, never to UIKit's focus as well.
@interface PiratesStartController : GCEventViewController
@end
@implementation PiratesStartController
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
@end

enum { kRowStart = 0, kRowLogos, kRowFilms, kRowVibration, kRowPicture, kRowCount };

@interface PiratesStart : NSObject
@property(nonatomic, strong) UIWindow* window;
@property(nonatomic, strong) UILabel* about;
@property(nonatomic, strong) NSMutableArray<UILabel*>* rows;
@property(nonatomic, strong) CADisplayLink* link;
@end

@implementation PiratesStart {
    start_menu::Menu _menu;
    Game _game;
    Choices _choices;
    bool _done, _graphics_ok;
}

- (UILabel*)label:(CGFloat)size bold:(BOOL)bold {
    UILabel* l = [UILabel new];
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textColor = UIColor.whiteColor;
    l.numberOfLines = 0;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)openWindow {
    UIWindowScene* scene = nil;
    for (UIScene* s in UIApplication.sharedApplication.connectedScenes)
        if ([s isKindOfClass:UIWindowScene.class]) scene = (UIWindowScene*)s;
    self.window = scene ? [[UIWindow alloc] initWithWindowScene:scene] : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.windowLevel = UIWindowLevelNormal + 2;  // SDL's launch window is at + 1
    PiratesStartController* controller = [PiratesStartController new];
    self.window.rootViewController = controller;
    UIView* s = controller.view;
    s.backgroundColor = [UIColor colorWithRed:0.04 green:0.10 blue:0.17 alpha:1];

    UILabel* title = [self label:26 bold:YES];
    title.text = @"Sid Meier's Pirates!";
    title.textColor = [UIColor colorWithRed:0.88 green:0.71 blue:0.30 alpha:1];
    [s addSubview:title];
    UIScrollView* scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [s addSubview:scroll];
    self.about = [self label:15 bold:NO];
    [scroll addSubview:self.about];
    UIStackView* stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [s addSubview:stack];
    self.rows = [NSMutableArray array];
    for (int i = 0; i < kRowCount; i++) {
        UILabel* row = [self label:18 bold:i == kRowStart];
        row.layer.cornerRadius = 8;
        row.layer.masksToBounds = YES;
        row.userInteractionEnabled = YES;
        row.tag = i;
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:36].active = YES;
        [row addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        [stack addArrangedSubview:row];
        [self.rows addObject:row];
    }
    UILayoutGuide* g = s.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:g.topAnchor constant:14],
        [title.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [stack.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:14],
        [stack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [stack.widthAnchor constraintEqualToAnchor:g.widthAnchor multiplier:0.42],
        [scroll.topAnchor constraintEqualToAnchor:g.topAnchor constant:18],
        [scroll.leadingAnchor constraintEqualToAnchor:stack.trailingAnchor constant:22],
        [scroll.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-12],
        [scroll.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-8],
        [self.about.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [self.about.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [self.about.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [self.about.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
    ]];
    [self.window makeKeyAndVisible];
}

// Looks at Documents again. Cheap enough for every return to the app.
- (void)refresh {
    _game = find_game(g_docs);
    _choices = read_choices(read_file(config_file()));
    NSMutableString* t = [NSMutableString string];
    if (!_graphics_ok) {
        [t appendString:@"This device's graphics chip cannot show the game's textures (BC compression). An iPhone 15 Pro or newer is needed.\n\n"];
    }
    if (!_game.ready()) {
        [t appendFormat:@"%@\n\n", ns(_game.problem)];
        [t appendString:@"Copy the folders \"Assets\" and \"custom\" of your own copy of Sid Meier's Pirates! (Steam or GOG) into this app's folder:\n"
                         "- on the phone: Files, On My iPhone, Pirates\n"
                         "- or by cable: Finder (Mac) or Apple Devices (Windows), Files, Pirates\n\n"
                         "On a PC they are in the game's install folder. Copy them whole, then press A here.\n\n"];
    } else {
        [t appendFormat:@"Game files found: %d archives, %d films, %.1f GB in all.\n\n", (int)_game.archives.size(), (int)_game.movies.size(),
                        _game.bytes / 1e9];
        if (!_game.without.empty()) [t appendFormat:@"%@\n\n", ns(_game.without)];
    }
    GCController* pad = GCController.current ?: GCController.controllers.firstObject;
    if (pad) [t appendFormat:@"Controller: %@\n\n", pad.vendorName ?: @"connected"];
    else [t appendString:@"NO CONTROLLER YET. The game is played with a controller only: connect one now.\n\n"];
    if (!g_last_end.empty() && g_last_end.find("background") == std::string::npos)
        [t appendFormat:@"The last session did not end by Quit (%@). Please send log-before.txt.\n\n", ns(g_last_end)];
    [t appendString:@"Saved games are in Saves, the log is log.txt, both in this app's folder."];
    if (![t isEqualToString:self.about.text ?: @""]) {
        std::string line = t.UTF8String;
        std::replace(line.begin(), line.end(), '\n', ' ');
        std::fprintf(stderr, "[start] %s\n", line.c_str());
        if (_game.ready()) {
            std::fprintf(stderr, "[start] game folder %s:", _game.folder == g_docs ? "Documents" : _game.folder.filename().c_str());
            for (const std::string& name : _game.archives) std::fprintf(stderr, " %s", name.c_str());
            for (const std::string& name : _game.movies) std::fprintf(stderr, " %s", name.c_str());
            std::fprintf(stderr, "\n");
        }
    }
    self.about.text = t;
    [self drawRows];
}

- (void)drawRows {
    NSArray<NSString*>* text = @[
        _game.ready() && _graphics_ok ? @"  Start  (A)" : @"  Check again  (A)",
        [NSString stringWithFormat:@"  Skip the company logos: %@", _choices.skip_logos ? @"On" : @"Off"],
        [NSString stringWithFormat:@"  Skip every film: %@", _choices.skip_films ? @"On" : @"Off"],
        [NSString stringWithFormat:@"  Phone vibration: %@", _choices.vibration ? @"On" : @"Off"],
        [NSString stringWithFormat:@"  Picture: %@", _choices.picture == 100 ? @"Full sharpness" : [NSString stringWithFormat:@"%d%% (cooler phone)", _choices.picture]],
    ];
    for (int i = 0; i < kRowCount; i++) {
        self.rows[i].text = text[i];
        const bool selected = _menu.selected() == i;
        self.rows[i].backgroundColor = selected ? [UIColor colorWithRed:0.88 green:0.71 blue:0.30 alpha:1] : [UIColor colorWithWhite:1 alpha:0.10];
        self.rows[i].textColor = selected ? UIColor.blackColor : UIColor.whiteColor;
    }
}

- (void)flip:(int)row {
    if (row == kRowLogos) _choices.skip_logos = !_choices.skip_logos;
    if (row == kRowFilms) _choices.skip_films = !_choices.skip_films;
    if (row == kRowVibration) _choices.vibration = !_choices.vibration;
    if (row == kRowPicture) _choices.picture = next_picture(_choices.picture);
    [self keep];
    if (row == kRowVibration && _choices.vibration) {  // a short taste of it
        for (int i = 0; i < 4; i++)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, i * 80 * (int64_t)NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                PiratesHapticsRumble(i < 3 ? 0.8f : 0, 0);
            });
    }
    [self drawRows];
}
- (void)keep {
    if (!write_file(config_file(), write_choices(read_file(config_file()), _choices)))
        std::fprintf(stderr, "[start] Config.ini could not be written\n");
}

- (void)mainButton {
    [self refresh];  // the files may have gone or come
    if (_game.ready() && _graphics_ok) _done = true;
}
- (void)tapped:(UITapGestureRecognizer*)tap {
    if (tap.view.tag == kRowStart) [self mainButton];
    else [self flip:(int)tap.view.tag];
}
// Every frame: the controller is read, never waited for.
- (void)tick:(CADisplayLink*)link {
    GCExtendedGamepad* pad = (GCController.current ?: GCController.controllers.firstObject).extendedGamepad;
    if (_done || !pad || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        _menu.reset();
        return;
    }
    start_menu::Raw r;
    r.up = pad.dpad.up.pressed, r.down = pad.dpad.down.pressed, r.left = pad.dpad.left.pressed, r.right = pad.dpad.right.pressed;
    r.dpad_x = pad.dpad.xAxis.value, r.dpad_y = pad.dpad.yAxis.value;
    r.stick_x = pad.leftThumbstick.xAxis.value, r.stick_y = pad.leftThumbstick.yAxis.value;
    r.a = pad.buttonA.pressed, r.start = pad.buttonMenu.pressed;
    const start_menu::Result result = _menu.poll(r, kRowCount);
    if (result.moved) [self drawRows];
    if (result.main) [self mainButton];
    else if (result.chosen > 0) [self flip:result.chosen];
    else if (result.side > 0) [self flip:result.side];
}
- (void)changed:(NSNotification*)note {
    _menu.reset();
    [self refresh];
}

// Returns when the player starts the game.
- (Game)run:(BOOL)atOnce {
    id<MTLDevice> metal = MTLCreateSystemDefaultDevice();
    _graphics_ok = metal && metal.supportsBCTextureCompression;
    std::fprintf(stderr, "[app] graphics: %s, BC textures %s\n", metal.name.UTF8String ?: "none", _graphics_ok ? "yes" : "NO");
#if defined(PIRATES_IOS_SIMULATOR)
    _graphics_ok = metal != nil;  // the Simulator never has them; the start screen and what follows can be tried all the same
#endif
    [self openWindow];
    [self refresh];
    if (atOnce) [self mainButton];
    NSArray<NSNotificationName>* names = @[GCControllerDidConnectNotification, GCControllerDidDisconnectNotification,
                                           GCControllerDidBecomeCurrentNotification, UIApplicationDidBecomeActiveNotification];
    for (NSNotificationName name in names)
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    while (!_done) {
        @autoreleasepool {
            [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
        }
    }
    [self.link invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self keep];
    std::fprintf(stderr, "[start] starting: skip logos %d, skip films %d, vibration %d, picture %d%%\n", _choices.skip_logos,
                 _choices.skip_films, _choices.vibration, _choices.picture);
    return _game;
}
- (void)close {
    self.window.hidden = YES;
    self.window = nil;
}
@end

// What a game that could not start leaves behind: a page saying so, until A or a tap closes the app.
static void show_failure(int code) {
    PiratesStart* page = [PiratesStart new];
    [page openWindow];
    page.about.text = [NSString stringWithFormat:@"The game stopped with an error (%d).\n\nThe reason is at the end of log.txt in this app's folder "
                                                  "(Files, On My iPhone, Pirates). Close the app and open it again to try once more.", code];
    for (UILabel* row in page.rows) row.hidden = YES;
    for (;;) [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:1]];
}

int main(int argc, char* argv[]) {
    @autoreleasepool {
        NSURL* docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL* library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
        g_docs = docs.fileSystemRepresentation;
        g_running = fs::path(library.fileSystemRepresentation) / "running.txt";
        std::error_code ec;
        fs::create_directories(g_docs / "Saves", ec);  // also makes the app's folder show in Files
        open_log();

        PiratesStart* start = [PiratesStart new];
#if defined(PIRATES_IOS_SIMULATOR)
        const bool test = argc > 1;  // tests (ios/sim-game.sh): the game's own arguments, and no wait at the start screen
#else
        const bool test = false;
#endif
        const Game game = [start run:test];

        // The container's path changes with every install, so nothing of it is ever kept: these are set at each start.
        setenv("PIRATES_GAME_DIR", game.folder.c_str(), 1);
        setenv("PIRATES64_DOCUMENTS", (g_docs / "Saves").c_str(), 1);  // Config.ini is beside it (WinMain.cpp)
        setenv("PIRATES_D3D9METAL_LOG", (g_docs / "graphics.log").c_str(), 1);
        setenv("PIRATES64_DEBUG", "1", 1);  // the game's remarks in the log
        SDL_SetHint(SDL_HINT_AUDIO_CATEGORY, "playback");  // sound with the silent switch on
        SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS, "0");     // a hand on the glass is not a click
        SDL_SetHint(SDL_HINT_ORIENTATIONS, "LandscapeLeft LandscapeRight");
        SDL_SetHint(SDL_HINT_IOS_HIDE_HOME_INDICATOR, "1");
        UIApplication.sharedApplication.idleTimerDisabled = YES;
        g_playing = true;
        note_running("playing");
        [start close];
        start = nil;

        char* arguments[] = {argv[0], nullptr};
        const int code = test ? PiratesMain(argc, argv) : PiratesMain(1, arguments);
        std::fprintf(stderr, "[app] the game ended with %d\n", code);
        fs::remove(g_running, ec);
        if (code != 0) show_failure(code);
        fflush(nullptr);
        _exit(0);  // iOS has no "back to the desktop" for an app whose main returned; Quit means closed
    }
}
