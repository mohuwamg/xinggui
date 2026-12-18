// Run each version in a fresh process. The off-screen AppKit host never locks the user's Mac.
#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <sys/resource.h>

@interface ScreenSaverView (XingGuiBenchmark)
- (void)suspendScene;
- (void)resumeScene;
@end
static int compareDouble(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}
static double memory(void) {
    task_vm_info_data_t info = {};
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t status = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count);
    if (status != KERN_SUCCESS) abort();
    return (double)info.phys_footprint / 1048576;
}
static double cpu(void) {
    struct rusage r;
    getrusage(RUSAGE_SELF, &r);
    return r.ru_utime.tv_sec + r.ru_stime.tv_sec + (r.ru_utime.tv_usec + r.ru_stime.tv_usec) * 1e-6;
}
static void drain(double duration) {
    double end = CACurrentMediaTime() + duration;
    do {
        @autoreleasepool {
            [CATransaction flush];
            NSTimeInterval left = end - CACurrentMediaTime();
            if (left > 0) [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode
                                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:left]];
        }
    } while (CACurrentMediaTime() < end);
}
static int layers(CALayer *layer) {
    int count = layer ? 1 : 0;
    for (CALayer *child in layer.sublayers) count += layers(child);
    return count;
}
static void refresh(NSWindow *window) {
    [window.contentView layoutSubtreeIfNeeded];
    [window displayIfNeeded];
    [CATransaction flush];
}

int main(int argc, const char *argv[]) {
    if (argc < 2) return 64;
    @autoreleasepool {
        [NSApplication sharedApplication];
        int displays = argc > 2 ? MAX(1, atoi(argv[2])) : 1;
        double duration = argc > 3 ? atof(argv[3]) : 10;
        int cycles = argc > 4 ? MAX(1, atoi(argv[4])) : 20;
        BOOL preview = argc > 5 && atoi(argv[5]);
        int screen = argc > 6 ? atoi(argv[6]) : -1;
        BOOL wake = argc > 7 && atoi(argv[7]);
        if (screen >= 0 && (screen >= (int)NSScreen.screens.count || displays != 1)) return 64;
        NSMutableArray<NSWindow *> *windows = [NSMutableArray array];
        for (int i = 0; i < displays; ++i) {
            NSRect rect = preview ? NSMakeRect(0,0,320,200) : NSMakeRect(0,0,2560,1600);
            if (!preview && displays > 1 && i < (int)NSScreen.screens.count) rect = NSScreen.screens[i].frame;
            if (!preview && screen >= 0) rect = NSScreen.screens[screen].frame;
            NSWindow *window = [[NSWindow alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless
                                                            backing:NSBackingStoreBuffered defer:NO];
            window.releasedWhenClosed = NO;
            window.contentView.wantsLayer = YES;
            [windows addObject:window];
            refresh(window);
        }
        NSBundle *bundle = [NSBundle bundleWithPath:[NSString stringWithUTF8String:argv[1]]];
        NSError *error = nil;
        if (![bundle loadAndReturnError:&error]) { NSLog(@"%@", error); return 1; }
        Class type = bundle.principalClass;
        if (![type isSubclassOfClass:ScreenSaverView.class]) return 2;
        drain(0.25);
        double base = memory();
        printf("host=%.2f MiB displays=%d preview=%d\n",base,displays,preview);
        double start = CACurrentMediaTime(), startCPU = cpu();
        NSMutableArray<ScreenSaverView *> *views = [NSMutableArray array];
        @autoreleasepool {
            for (NSWindow *window in windows) {
                ScreenSaverView *view = [[type alloc] initWithFrame:window.contentView.bounds isPreview:preview];
                [window.contentView addSubview:view];
                [views addObject:view];
                [view startAnimation];
                refresh(window);
            }
        }
        double coldCPU = cpu() - startCPU, cold = CACurrentMediaTime() - start;
        int totalLayers = 0, firstLayers = 0;
        @autoreleasepool {
            firstLayers = layers(views[0].layer);
            for (ScreenSaverView *view in views) totalLayers += layers(view.layer);
        }
        printf("first_ms=%.2f first_cpu_ms=%.2f initial_delta_MiB=%.2f interval=%.4f layers=%d total_layers=%d\n",
               cold*1000, coldCPU*1000, memory()-base, views[0].animationTimeInterval, firstLayers, totalLayers);
        fflush(stdout);
        drain(0.6);
        CALayer *hand = nil;
        @autoreleasepool {
            for (ScreenSaverView *view in views) {
                CALayer *root = (view.subviews.firstObject.layer ?: view.layer).sublayers.firstObject;
                if (!root) return 3;
                BOOL wheel = !root.name || [root.name isEqualToString:@"wheel"];
                if (wheel) hand = root.sublayers[1].sublayers.lastObject;
                printf("style=%s ",root.name.UTF8String ?: "wheel");
            }
        }
        puts("");
        CGAffineTransform old = hand ? hand.affineTransform : CGAffineTransformIdentity;
        start = CACurrentMediaTime();
        startCPU = cpu();
        drain(duration);
        double runCPU = cpu()-startCPU, run = CACurrentMediaTime()-start;
        printf("run_s=%.2f cpu_one_core_pct=%.4f active_delta_MiB=%.2f dial_changed=%d\n",
               run, 100*runCPU/run, memory()-base, hand ? !CGAffineTransformEqualToTransform(old,hand.affineTransform) : -1);
        hand = nil;
        @autoreleasepool {
            for (ScreenSaverView *view in views) {
                if (wake) [view suspendScene]; else [view stopAnimation];
            }
            for (NSWindow *window in windows) refresh(window);
        }
        drain(0.25);
        printf("stopped_delta_MiB=%.2f remaining_subviews=%lu\n",memory()-base,(unsigned long)views[0].subviews.count);
        fflush(stdout);
        double restartCPU=0, restartTime=0, maxActive=0;
        double *times = calloc(cycles, sizeof(double));
        double *costs = calloc(cycles, sizeof(double));
        for (int i=0; i<cycles; ++i) {
            @autoreleasepool {
                start = CACurrentMediaTime();
                startCPU = cpu();
                for (ScreenSaverView *view in views) {
                    if (wake) [view resumeScene]; else [view startAnimation];
                }
                for (NSWindow *window in windows) refresh(window);
                costs[i] = cpu() - startCPU;
                times[i] = CACurrentMediaTime() - start;
                if (times[i] > 0.035) {
                    printf("slow_cycle=%d wall_ms=%.3f cpu_ms=%.3f\n", i+1, 1000*times[i], 1000*costs[i]);
                }
                restartCPU += costs[i];
                restartTime += times[i];
                drain(0.015);
                maxActive = MAX(maxActive,memory()-base);
                for (ScreenSaverView *view in views) {
                    if (wake) [view suspendScene]; else [view stopAnimation];
                    if (view.layer.sublayers.count) return 4;
                }
                for (NSWindow *window in windows) refresh(window);
            }
            drain(0.02);
            if (i==0 || i==cycles/2 || i==cycles-1) printf("after_stop_%d_MiB=%.2f\n", i+1,memory()-base);
        }
        printf("cycles=%d restart_ms=%.3f restart_cpu_ms=%.3f max_restart_delta_MiB=%.2f\n",
               cycles, 1000*restartTime/cycles, 1000*restartCPU/cycles, maxActive);
        qsort(times, cycles, sizeof(double), compareDouble);
        qsort(costs, cycles, sizeof(double), compareDouble);
        int p95 = (int)ceil(0.95 * cycles) - 1;
        printf("mode=%s p50_ms=%.3f p95_ms=%.3f p95_cpu_ms=%.3f max_ms=%.3f\n",
               wake ? "wake" : "restart", 1000*times[(cycles-1)/2], 1000*times[p95],
               1000*costs[p95], 1000*times[cycles-1]);
        free(times);
        free(costs);
        for (ScreenSaverView *view in views) {
            [view stopAnimation];
            [view removeFromSuperview];
        }
        [views removeAllObjects];
        drain(0.4);
        printf("detached_delta_MiB=%.2f\n",memory()-base);
    }
    return 0;
}
