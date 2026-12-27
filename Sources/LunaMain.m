#import "LCHost.h"
#import "Luna-Bridging-Header.h"
@import ObjectiveC;
#include <dlfcn.h>

// Sources/LunaTab.swift
void LunaDidLoad(void);
void LunaDidStart(void);
UIViewController *LunaMakeViewController(void);
void LunaOpenSourceLink(NSURL *url);

static NSString *const LunaTag = @"luna";

// livecontainer://luna-source?url=<source>
@interface LunaSourceLinkHandler : NSObject <LCURLHandler>
@end

@implementation LunaSourceLinkHandler
- (void)handleURL:(NSURL *)url {
    LunaOpenSourceLink(url);
    Class helper = objc_getClass("LCUITweakHelper");
    if ([helper respondsToSelector:@selector(selectTab:)]) [helper selectTab:LunaTag];
}
@end

__attribute__((constructor))
static void LunaInit(void) {
    Class helper = objc_getClass("LCUITweakHelper");
    if (![helper respondsToSelector:@selector(registerTabBarItem:tag:tabBarText:tabBarSystemImage:)]) return;
    LunaDidLoad();
    [helper registerTabBarItem:^{
        return LunaMakeViewController();
    } tag:LunaTag tabBarText:@"Luna" tabBarSystemImage:@"moon.stars.fill"];
    if ([helper respondsToSelector:@selector(registerURLHandlerForHost:handler:)]) {
        [helper registerURLHandlerForHost:@"luna-source" handler:[LunaSourceLinkHandler new]];
    }
    // After LiveContainer's UI is up
    dispatch_async(dispatch_get_main_queue(), ^{
        LunaDidStart();
    });
}

void LunaSetBadge(NSString *_Nullable text) {
    Class helper = objc_getClass("LCUITweakHelper");
    if ([helper respondsToSelector:@selector(setBadge:forTab:)]) [helper setBadge:text forTab:LunaTag];
}

UIViewController *_Nonnull (^_Nullable LunaSettingsPage(NSString *fileName))(void) {
    Class helper = objc_getClass("LCUITweakHelper");
    if (![helper respondsToSelector:@selector(settingsPageForAddOn:)]) return nil;
    return [helper settingsPageForAddOn:[@"external." stringByAppendingString:fileName]];
}

BOOL LunaRestart(void) {
    Class shared = objc_getClass("LCSharedUtils");
    if (![shared respondsToSelector:@selector(launchToGuestAppWithClassicMode:)]) return NO;
    return [shared launchToGuestAppWithClassicMode:0];
}

BOOL LunaExtract(NSURL *zip, NSURL *folder) {
    void *host = dlopen("@executable_path/Frameworks/LiveContainerSwiftUI.framework/LiveContainerSwiftUI", RTLD_LAZY | RTLD_NOLOAD);
    int (*extract)(NSString *, NSString *, NSProgress *) = host ? dlsym(host, "extract") : NULL;
    return extract && extract(zip.path, folder.path, nil) == 0;
}

static NSError *LunaError(NSString *message) {
    return [NSError errorWithDomain:@"com.nightcontainer.luna" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

void LunaSign(NSURL *executable, void (^completionHandler)(NSError *_Nullable error)) {
    Class utils = objc_getClass("LCUtils"), shared = objc_getClass("LCSharedUtils");
    if (![utils respondsToSelector:@selector(signFilesWithURLs:completionHandler:)]
        || ![shared respondsToSelector:@selector(certificatePassword)]) {
        completionHandler(LunaError(@"This version of LiveContainer can't sign add-ons."));
        return;
    }
    if (![shared certificatePassword]) {
        completionHandler(LunaError(@"Import a certificate in LiveContainer's settings to install add-ons."));
        return;
    }
    // LiveContainer does this before it signs a tweak too
    void (*patchARM64e)(NSURL *) = dlsym(RTLD_DEFAULT, "LCPatchAppBundleFixupARM64eSlice");
    if (patchARM64e) patchARM64e(executable);

    [utils signFilesWithURLs:@[executable] completionHandler:^(BOOL success, NSError *error) {
        completionHandler(success ? nil : error ?: LunaError(@"The add-on couldn't be signed."));
    }];
}
