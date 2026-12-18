#import <UIKit/UIKit.h>
#ifdef DIANMO_QWEN
#import "Voice.h"
#endif

@interface App : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
#ifdef DIANMO_QWEN
@property (strong, nonatomic) Voice *voice;
#endif
@end
@implementation App
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller = [UIViewController new];
    self.window.rootViewController = controller;
    UIView *view = controller.view;
    view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    UIScrollView *scroller = [UIScrollView new];
    scroller.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:scroller];
    UIStackView *page = [UIStackView new];
    page.axis = UILayoutConstraintAxisVertical;
    page.spacing = 18;
    page.translatesAutoresizingMaskIntoConstraints = NO;
    [scroller addSubview:page];
    UILayoutGuide *safe = view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroller.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroller.leftAnchor constraintEqualToAnchor:safe.leftAnchor],
        [scroller.rightAnchor constraintEqualToAnchor:safe.rightAnchor],
        [scroller.bottomAnchor constraintEqualToAnchor:view.keyboardLayoutGuide.topAnchor],
        [page.topAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.topAnchor constant:38],
        [page.bottomAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.bottomAnchor constant:-28],
        [page.leftAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.leftAnchor constant:24],
        [page.rightAnchor constraintEqualToAnchor:scroller.contentLayoutGuide.rightAnchor constant:-24],
        [page.widthAnchor constraintEqualToAnchor:scroller.frameLayoutGuide.widthAnchor constant:-48]
    ]];
    UILabel *title = [UILabel new];
    title.text = @"点墨";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleLargeTitle];
    [page addArrangedSubview:title];
    UILabel *tip = [UILabel new];
    tip.numberOfLines = 0;
    tip.text = @"打开设置 › 通用 › 键盘 › 键盘 › 添加新键盘，选择点墨。\n\n长按地球键切换到点墨。试试全拼、九键，或滑动空格移动光标。无需完全访问。";
    [page addArrangedSubview:tip];
    UITextView *sample = [UITextView new];
    sample.layer.cornerRadius = 10;
    sample.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];
    sample.accessibilityLabel = @"试打区";
    [sample.heightAnchor constraintEqualToConstant:110].active = YES;
    [page addArrangedSubview:sample];
#ifdef DIANMO_QWEN
    self.voice = [[Voice alloc] initWithPage:page output:sample];
#endif
    [self.window makeKeyAndVisible];
    return YES;
}
#ifdef DIANMO_QWEN
- (void)applicationDidEnterBackground:(UIApplication *)app { [self.voice cancel]; }
#endif
@end
int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, @"App"); }
}
