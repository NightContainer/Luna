// The parts of LiveContainer that Luna uses. They are looked up at runtime, not linked.

@import UIKit;

NS_ASSUME_NONNULL_BEGIN

// LCUITweakHelper.h: the add-on API

@protocol LCURLHandler <NSObject>
- (void)handleURL:(NSURL *)url;
@end

@interface LCUITweakHelper : NSObject
+ (void)registerTabBarItem:(UIViewController * (^)(void))vcBuilder
                       tag:(NSString *)tag
                tabBarText:(NSString *)tabBarText
         tabBarSystemImage:(NSString *)tabBarSystemImage;
+ (void)registerURLHandlerForHost:(NSString *)host handler:(NSObject<LCURLHandler> *)handler;
/// `identifier` is "external." and the add-on's file name. nil if it has no page, or isn't loaded.
+ (nullable UIViewController * (^)(void))settingsPageForAddOn:(NSString *)identifier;
+ (void)registerSettingsPage:(UIViewController * (^)(void))builder;
+ (BOOL)selectTab:(NSString *)tag;
+ (BOOL)setBadge:(nullable NSString *)text forTab:(NSString *)tag;
@end

// Not part of the add-on API

@interface LCUtils : NSObject
+ (nullable NSProgress *)signFilesWithURLs:(NSArray<NSURL *> *)urls
                         completionHandler:(void (^)(BOOL success, NSError *_Nullable error))completionHandler;
@end

@interface LCSharedUtils : NSObject
+ (nullable NSString *)certificatePassword;
/// Opens LiveContainer again and ends this process. It starts the app chosen in its settings, or itself if there is none.
+ (BOOL)launchToGuestAppWithClassicMode:(NSUInteger)classicMode;
@end

NS_ASSUME_NONNULL_END
