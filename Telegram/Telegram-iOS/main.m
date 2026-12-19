#import <UIKit/UIKit.h>

int main(int argc, char *argv[]) {
    @autoreleasepool {
#ifdef DWELGRAM
        return UIApplicationMain(argc, argv, @"Application", @"DwelGramDelegate");
#else
        return UIApplicationMain(argc, argv, @"Application", @"AppDelegate");
#endif
    }
}
