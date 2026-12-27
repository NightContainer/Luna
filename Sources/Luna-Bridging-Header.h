@import UIKit;

NS_ASSUME_NONNULL_BEGIN

/// Signs a Mach-O file with the certificate imported into LiveContainer. `error` is nil on success.
void LunaSign(NSURL *executable, void (^completionHandler)(NSError *_Nullable error));

/// Unzips with LiveContainer's own function
BOOL LunaExtract(NSURL *zip, NSURL *folder);

void LunaSetBadge(NSString *_Nullable text);

/// nil if the add-on has no settings page
UIViewController *_Nonnull (^_Nullable LunaSettingsPage(NSString *fileName))(void);

BOOL LunaRestart(void);

NS_ASSUME_NONNULL_END
