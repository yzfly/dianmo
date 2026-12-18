#import <UIKit/UIKit.h>
#import "keyboard.h"

@interface DianmoKeyboard : UIInputViewController
@end

@implementation DianmoKeyboard {
    Keyboard _kb;
    NSData *_dictionary;
    UIStackView *_board, *_bar;
    UIScrollView *_strip;
    NSLayoutConstraint *_height;
    NSInteger _drawn;
    NSTimer *_repeat;
    NSUUID *_document;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    NSURL *url = [NSBundle.mainBundle URLForResource:@"dict" withExtension:@"bin"];
    _dictionary = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
    _kb.dict = _dictionary.bytes;
    _kb.size = _dictionary.length;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    _board = [UIStackView new];
    _board.axis = UILayoutConstraintAxisVertical;
    _board.distribution = UIStackViewDistributionFillEqually;
    _board.spacing = 5;
    _board.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_board];
    UILayoutGuide *guide = self.view.safeAreaLayoutGuide;
    _height = [self.view.heightAnchor constraintEqualToConstant:260];
    _height.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [_board.topAnchor constraintEqualToAnchor:guide.topAnchor constant:3],
        [_board.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-6],
        [_board.leftAnchor constraintEqualToAnchor:guide.leftAnchor constant:3],
        [_board.rightAnchor constraintEqualToAnchor:guide.rightAnchor constant:-3],
        _height
    ]];
    _strip = [UIScrollView new];
    _strip.showsHorizontalScrollIndicator = NO;
    [_board addArrangedSubview:_strip];
    _bar = [UIStackView new];
    _bar.translatesAutoresizingMaskIntoConstraints = NO;
    [_strip addSubview:_bar];
    UILayoutGuide *content = _strip.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_bar.topAnchor constraintEqualToAnchor:content.topAnchor],
        [_bar.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [_bar.leftAnchor constraintEqualToAnchor:content.leftAnchor],
        [_bar.rightAnchor constraintEqualToAnchor:content.rightAnchor],
        [_bar.heightAnchor constraintEqualToAnchor:_strip.frameLayoutGuide.heightAnchor],
        [_bar.widthAnchor constraintGreaterThanOrEqualToAnchor:_strip.frameLayoutGuide.widthAnchor]
    ]];
    _drawn = -1;
    [self resetInput];
}
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    _height.constant = w >= 760 && self.traitCollection.verticalSizeClass != UIUserInterfaceSizeClassCompact
        ? 315 : self.traitCollection.verticalSizeClass == UIUserInterfaceSizeClassCompact ? 205 : 265;
}
- (void)resetInput {
    [self stopRepeat];
    _document = self.textDocumentProxy.documentIdentifier;
    UIKeyboardType type = self.textDocumentProxy.keyboardType;
    BOOL number = type == UIKeyboardTypeNumberPad || type == UIKeyboardTypeDecimalPad ||
        type == UIKeyboardTypePhonePad || type == UIKeyboardTypeASCIICapableNumberPad;
    int mode = (int)[NSUserDefaults.standardUserDefaults integerForKey:@"layout"];
    dm_reset(&_kb, number ? DM_NUMBERS : mode);
    [self render];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self resetInput];
}
- (void)viewWillDisappear:(BOOL)animated {
    [self stopRepeat];
    dm_reset(&_kb, DM_PINYIN);
    [super viewWillDisappear:animated];
}
- (void)textDidChange:(id<UITextInput>)textInput {
    [super textDidChange:textInput];
    if (_board && ![_document isEqual:self.textDocumentProxy.documentIdentifier]) [self resetInput];
}

- (UIButton *)button:(NSString *)name {
    UIButton *v = [UIButton buttonWithType:UIButtonTypeSystem];
    [v setTitle:name forState:UIControlStateNormal];
    BOOL accent = [name isEqual:@"回车"];
    v.backgroundColor = accent ? UIColor.systemBlueColor : UIColor.secondarySystemGroupedBackgroundColor;
    [v setTitleColor:accent ? UIColor.whiteColor : UIColor.labelColor forState:UIControlStateNormal];
    v.layer.cornerRadius = 6;
    v.titleLabel.font = [UIFont systemFontOfSize:name.length > 1 ? 16 : 21];
    v.titleLabel.adjustsFontSizeToFitWidth = YES;
    v.titleLabel.minimumScaleFactor = 0.65;
    if ([name isEqual:@"换键盘"]) {
        [v addTarget:self action:@selector(handleInputModeListFromView:withEvent:) forControlEvents:UIControlEventAllTouchEvents];
    } else {
        [v addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    }
    if ([name isEqual:@"⌫"]) {
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
        hold.minimumPressDuration = 0.38;
        [v addGestureRecognizer:hold];
    } else if ([name isEqual:@"空格"]) {
        [v addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(slide:)]];
    }
    return v;
}
- (void)stopRepeat {
    [_repeat invalidate];
    _repeat = nil;
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) {
        [self stopRepeat];
        [self tap:(UIButton *)g.view];
        __weak typeof(self) owner = self;
        _repeat = [NSTimer scheduledTimerWithTimeInterval:0.07 repeats:YES block:^(NSTimer *timer) {
            [owner tap:(UIButton *)g.view];
        }];
    } else if (g.state != UIGestureRecognizerStateChanged) [self stopRepeat];
}
- (void)slide:(UIPanGestureRecognizer *)g {
    CGFloat x = [g translationInView:self.view].x;
    if (!_kb.raw[0] && fabs(x) >= 12) {
        [self.textDocumentProxy adjustTextPositionByCharacterOffset:x < 0 ? -1 : 1];
        [g setTranslation:CGPointZero inView:self.view];
    }
}
- (void)tap:(UIButton *)button {
    int old = _kb.mode;
    int action = button.tag ? dm_pick(&_kb, (int)button.tag - 1) : dm_key(&_kb, button.currentTitle.UTF8String);
    if (_kb.mode != old && _kb.mode <= DM_ENGLISH)
        [NSUserDefaults.standardUserDefaults setInteger:_kb.mode forKey:@"layout"];
    switch (action) {
        case DM_TEXT: [self.textDocumentProxy insertText:@(_kb.output)]; break;
        case DM_ENTER: [self.textDocumentProxy insertText:@"\n"]; break;
        case DM_DELETE: [self.textDocumentProxy deleteBackward]; break;
        case DM_LEFT: [self.textDocumentProxy adjustTextPositionByCharacterOffset:-1]; break;
        case DM_RIGHT: [self.textDocumentProxy adjustTextPositionByCharacterOffset:1]; break;
        case DM_HIDE: [self dismissKeyboard]; break;
    }
    [self render];
}
- (void)render {
    if (_drawn != _kb.mode) {
        [self stopRepeat];
        _drawn = _kb.mode;
        for (UIView *row in _board.arrangedSubviews) if (row != _strip) [row removeFromSuperview];
        for (int r = 0; r < 4; ++r) {
            UIStackView *row = [UIStackView new];
            row.spacing = 4;
            UIButton *first = nil;
            for (NSString *name in [@(dm_row(&_kb, r)) componentsSeparatedByString:@" "]) {
                UIButton *key = [self button:name];
                [row addArrangedSubview:key];
                if (!first) first = key;
                else {
                    CGFloat weight = [name isEqual:@"空格"] ? 3 : [name isEqual:@"回车"] ? 1.6 : 1;
                    [key.widthAnchor constraintEqualToAnchor:first.widthAnchor multiplier:weight].active = YES;
                }
            }
            [_board addArrangedSubview:row];
        }
    }
    for (UIView *v in _bar.arrangedSubviews) [v removeFromSuperview];
    _strip.contentOffset = CGPointZero;
    if (!_kb.raw[0]) {
        _bar.distribution = UIStackViewDistributionFillEqually;
        for (NSString *name in @[@"换键盘", @"符号", @"←", @"→", @"收起"]) {
            UIButton *key = [self button:name];
            key.titleLabel.font = [UIFont systemFontOfSize:15];
            key.backgroundColor = UIColor.clearColor;
            [_bar addArrangedSubview:key];
        }
    } else {
        _bar.distribution = UIStackViewDistributionFill;
        for (int i = -1; i < _kb.count; ++i) {
            UIButton *v = [self button:i < 0 ? @(_kb.raw) : @(_kb.choices[i])];
            v.tag = i + 1;
            if (i < 0) {
                [v removeTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
                [v addTarget:self action:@selector(commitRaw) forControlEvents:UIControlEventTouchUpInside];
                [v setTitleColor:UIColor.systemBlueColor forState:UIControlStateNormal];
            }
            v.backgroundColor = UIColor.clearColor;
            [v.widthAnchor constraintGreaterThanOrEqualToConstant:MAX(48, v.intrinsicContentSize.width + 24)].active = YES;
            [_bar addArrangedSubview:v];
        }
    }
}
- (void)commitRaw {
    [self tap:[self button:@"回车"]];
}
@end
