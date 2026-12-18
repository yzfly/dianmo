#import <UIKit/UIKit.h>
@interface Voice : NSObject
- (instancetype)initWithPage:(UIStackView *)page output:(UITextView *)output;
- (void)cancel;
@end
