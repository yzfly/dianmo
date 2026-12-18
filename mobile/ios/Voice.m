#import "Voice.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import "qwen.h"

enum { MaxSamples = 30 * 16000 };
typedef struct {
    float data[MaxSamples];
    int count;
} Capture;

static void input(void *context, AudioQueueRef queue, AudioQueueBufferRef buffer,
                  const AudioTimeStamp *time, UInt32 packets, const AudioStreamPacketDescription *desc) {
    Capture *c = context;
    const int16_t *src = buffer->mAudioData;
    for (UInt32 i = 0; i < buffer->mAudioDataByteSize / 2 && c->count < MaxSamples; i++)
        c->data[c->count++] = src[i] / 32768.f;
    if (c->count < MaxSamples) AudioQueueEnqueueBuffer(queue, buffer, 0, NULL);
}

@implementation Voice {
    UISwitch *_enabled;
    UIButton *_mic;
    UILabel *_status;
    UITextView *_output;
    NSUInteger _generation;
    AudioQueueRef _queue;
    Capture *_capture;
    dispatch_queue_t _worker;
}
- (instancetype)initWithPage:(UIStackView *)page output:(UITextView *)output {
    if (!(self = [super init])) return nil;
    _worker = dispatch_queue_create("io.yzfly.dianmo.voice", DISPATCH_QUEUE_SERIAL);
    _output = output;
    UILabel *label = [UILabel new];
    label.text = @"离线听写 · Qwen3-ASR-0.6B";
    _enabled = [UISwitch new];
    _enabled.accessibilityLabel = label.text;
    _enabled.on = [NSUserDefaults.standardUserDefaults boolForKey:@"qwen"];
    [_enabled addTarget:self action:@selector(change) forControlEvents:UIControlEventValueChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label, _enabled]];
    [page addArrangedSubview:row];
    _mic = [UIButton buttonWithType:UIButtonTypeSystem];
    [_mic addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    [_mic.heightAnchor constraintGreaterThanOrEqualToConstant:46].active = YES;
    [page addArrangedSubview:_mic];
    _status = [UILabel new];
    _status.numberOfLines = 0;
    [page addArrangedSubview:_status];
    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    [copy setTitle:@"复制文字" forState:UIControlStateNormal];
    [copy addTarget:self action:@selector(copyText) forControlEvents:UIControlEventTouchUpInside];
    [page addArrangedSubview:copy];
    [self cancel];
    return self;
}
- (void)copyText {
    if (_output.text.length) {
        UIPasteboard.generalPasteboard.string = _output.text;
        _status.text = @"已复制，可以粘贴到其他应用。";
    }
}
- (void)change {
    [NSUserDefaults.standardUserDefaults setBool:_enabled.on forKey:@"qwen"];
    [self cancel];
}
- (void)releaseMic {
    if (_queue) {
        AudioQueueStop(_queue, true);
        AudioQueueDispose(_queue, true);
        _queue = NULL;
        [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
    }
}
- (void)cancel {
    ++_generation;
    [self releaseMic];
    free(_capture);
    _capture = NULL;
    _mic.enabled = _enabled.on;
    [_mic setTitle:@"开始听写" forState:UIControlStateNormal];
    _status.text = @"在点墨内录音，最长 30 秒。识别结果会添加到上方文本框。";
}
- (void)toggle {
    if (!_enabled.on) return;
    if (_queue) { [self finish]; return; }
    [_output resignFirstResponder];
    _mic.enabled = NO;
    NSUInteger generation = ++_generation;
    [AVAudioSession.sharedInstance requestRecordPermission:^(BOOL granted) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self->_generation || !self->_enabled.on) return;
            if (!granted || ![self begin]) {
                [self cancel];
                self->_status.text = @"无法录音，请检查系统设置中的麦克风权限。";
                return;
            }
            self->_mic.enabled = YES;
            [self->_mic setTitle:@"结束听写" forState:UIControlStateNormal];
            self->_status.text = @"正在录音…";
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                if (generation == self->_generation && self->_queue) [self finish];
            });
        });
    }];
}
- (BOOL)begin {
    AVAudioSession *audio = AVAudioSession.sharedInstance;
    if (![audio setCategory:AVAudioSessionCategoryRecord error:nil] || ![audio setActive:YES error:nil]) return NO;
    _capture = calloc(1, sizeof(Capture));
    AudioStreamBasicDescription format = {16000, kAudioFormatLinearPCM,
        kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, 2, 1, 2, 1, 16, 0};
    if (!_capture || AudioQueueNewInput(&format, input, _capture, NULL, NULL, 0, &_queue)) {
        [audio setActive:NO error:nil];
        return NO;
    }
    for (int i = 0; i < 3; i++) {
        AudioQueueBufferRef buf;
        if (AudioQueueAllocateBuffer(_queue, 4096, &buf) || AudioQueueEnqueueBuffer(_queue, buf, 0, NULL)) return NO;
    }
    return AudioQueueStart(_queue, NULL) == 0;
}
- (void)finish {
    [self releaseMic];
    Capture *samples = _capture;
    _capture = NULL;
    _mic.enabled = NO;
    _status.text = @"正在本机识别…";
    NSUInteger generation = _generation;
    NSString *dir = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"model"];
    dispatch_async(_worker, ^{
        char *result = dm_transcribe(dir.fileSystemRepresentation, samples->data, samples->count);
        free(samples);
        NSString *text = result ? @(result) : nil;
        free(result);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation != self->_generation || !self->_enabled.on) return;
            [self cancel];
            if (text.length) {
                [self->_output insertText:text];
                self->_status.text = @"识别完成。";
            } else self->_status.text = @"未识别到语音，请重试。";
        });
    });
}
@end
