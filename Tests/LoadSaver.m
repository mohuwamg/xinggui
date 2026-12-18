#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
#import <QuartzCore/QuartzCore.h>

@interface ScreenSaverView (XingGuiTestHooks)
- (void)suspendScene;
- (void)resumeScene;
@end

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "Failed at line %d: %s\n", __LINE__, #expr); return 1; } } while (0)

static id skyTexture(ScreenSaverView *view) {
    CALayer *root = view.layer.sublayers.firstObject;
    return [root.name isEqualToString:@"digital"] ? nil : root.sublayers.firstObject.contents;
}
static BOOL ready(ScreenSaverView *view) {
    CALayer *root = view.layer.sublayers.firstObject;
    if (![root.name isEqualToString:@"digital"]) return skyTexture(view) != nil;
    CALayer *face = root.sublayers.firstObject;
    return root.sublayers.count == 1 && [face.name isEqualToString:@"flipClock"] &&
           face.sublayers.count == 3 && [face.sublayers.lastObject.name isEqualToString:@"seconds"];
}

int main(int argc, const char *argv[]) {
    if (argc != 2) return 64;
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSBundle *bundle = [NSBundle bundleWithPath:[[NSString stringWithUTF8String:argv[1]] stringByStandardizingPath]];
        NSError *error = nil;
        if (![bundle loadAndReturnError:&error]) { NSLog(@"%@", error); return 1; }
        Class type = bundle.principalClass;
        CHECK([type isSubclassOfClass:ScreenSaverView.class]);
        for (int i = 0; i <= 1; ++i) {
            BOOL thumb = i == 1;
            NSRect rect = thumb ? NSMakeRect(0,0,320,200) : NSMakeRect(0,0,1600,1000);
            NSWindow *window = [[NSWindow alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless
                                                            backing:NSBackingStoreBuffered defer:NO];
            ScreenSaverView *view = [[type alloc] initWithFrame:rect isPreview:thumb];
            CHECK(view && view.isPreview == thumb && !view.isAnimating);
            [window.contentView addSubview:view];
            [view startAnimation];
            [view startAnimation];
            [view animateOneFrame];
            [view layoutSubtreeIfNeeded];
            CHECK(view.isAnimating && view.layer.sublayers.count == 1);
            CHECK(ready(view));
            CHECK(view.hasConfigureSheet && view.configureSheet.contentView);
            CALayer *root = view.layer.sublayers.firstObject;
            if ([root.name isEqualToString:@"wheel"]) {
                CALayer *clock = root.sublayers[1];
                CHECK(clock.sublayers.count == 8);
                // 11 two-character, 13 three-character and 36 four-character labels.
                CALayer *seconds = clock.sublayers.lastObject;
                CHECK(seconds.sublayers.count == 205);
                CHECK(seconds.sublayers.firstObject.contents != nil);
                CHECK(seconds.sublayers.firstObject.contents == seconds.sublayers.lastObject.contents);
            } else if ([root.name isEqualToString:@"digital"]) {
                CHECK(ready(view) && !skyTexture(view));
            } else { CHECK([root.name isEqualToString:@"sky"] && root.sublayers.count==1); }
            root = nil;
            // Two simultaneously running views must share resources and stop independently.
            ScreenSaverView *other = [[type alloc] initWithFrame:rect isPreview:thumb];
            [other startAnimation];
            CHECK(ready(view) && ready(other) && skyTexture(view) == skyTexture(other));
            [view stopAnimation];
            [view stopAnimation];
            [view animateOneFrame];
            CHECK(!view.isAnimating && !view.layer.sublayers.count && ready(other));
            [view startAnimation];
            CHECK(ready(view) && ready(other) && skyTexture(view) == skyTexture(other));
            [other stopAnimation];
            CHECK(ready(view));
            // Exercise the callbacks without changing the Mac's display or sleep state.
            for (int j=0; j<3; ++j) {
                [view suspendScene];
                CHECK(!view.layer.sublayers.count);
                [view resumeScene];
                CHECK(view.layer.sublayers.count == 1 && ready(view));
            }
            [view removeFromSuperview];
            CHECK(!view.isAnimating && !view.layer.sublayers.count);
            [view resumeScene];
            CHECK(!view.layer.sublayers.count);
        }
        id sharedSky = nil;
        NSMutableArray *all = [NSMutableArray array];
        for (NSScreen *screen in NSScreen.screens) {
            NSRect rect = (NSRect){NSZeroPoint,screen.frame.size};
            ScreenSaverView *view = [[type alloc] initWithFrame:rect isPreview:NO];
            [view startAnimation];
            [all addObject:view];
            CHECK(ready(view));
            if (skyTexture(view)) {
                if (sharedSky) CHECK(skyTexture(view) == sharedSky);
                sharedSky = skyTexture(view);
            }
            NSString *style = view.layer.sublayers.firstObject.name;
            CHECK(style != nil);
            printf("  %.0f × %.0f → %s\n",rect.size.width,rect.size.height,style.UTF8String);
        }
        for (ScreenSaverView *item in all) [item stopAnimation];
        puts("✓ 屏保载入、全屏与缩略图、重复启停、多屏资源共享、模拟休眠唤醒、窗口移除清理");
    }
    return 0;
}
