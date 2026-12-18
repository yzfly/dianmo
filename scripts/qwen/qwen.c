#include "qwen.h"
#include "c-api.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

char *dm_transcribe(const char *dir, const float *samples, int count) {
    if (!dir || strlen(dir) > 990 || !samples || count < 3200 || count > 30 * 16000) return NULL;
    int voiced = 0;
    for (int i = 0; i < count; ++i)
        if (samples[i] > 0.005f || samples[i] < -0.005f) ++voiced;
    if (voiced < 80) return NULL;

    char front[1024], enc[1024], dec[1024], tok[1024];
    snprintf(front, sizeof(front), "%s/conv_frontend.onnx", dir);
    snprintf(enc, sizeof(enc), "%s/encoder.int8.onnx", dir);
    snprintf(dec, sizeof(dec), "%s/decoder.int8.onnx", dir);
    snprintf(tok, sizeof(tok), "%s/tokenizer", dir);
    SherpaOnnxOfflineRecognizerConfig config = {0};
    config.decoding_method = "greedy_search";
    config.model_config.num_threads = 2;
    config.model_config.provider = "cpu";
    config.model_config.qwen3_asr.conv_frontend = front;
    config.model_config.qwen3_asr.encoder = enc;
    config.model_config.qwen3_asr.decoder = dec;
    config.model_config.qwen3_asr.tokenizer = tok;
    config.model_config.qwen3_asr.max_total_len = 512;
    config.model_config.qwen3_asr.max_new_tokens = 128;
    config.model_config.qwen3_asr.temperature = 1e-6f;
    config.model_config.qwen3_asr.top_p = 0.8f;
    config.model_config.qwen3_asr.seed = 42;
    config.model_config.qwen3_asr.hotwords = "";
    const SherpaOnnxOfflineRecognizer *rec = SherpaOnnxCreateOfflineRecognizer(&config);
    if (!rec) return NULL;
    char *text = NULL;
    const SherpaOnnxOfflineStream *stream = SherpaOnnxCreateOfflineStream(rec);
    if (stream) {
        SherpaOnnxAcceptWaveformOffline(stream, 16000, samples, count);
        SherpaOnnxDecodeOfflineStream(rec, stream);
        const SherpaOnnxOfflineRecognizerResult *result = SherpaOnnxGetOfflineStreamResult(stream);
        if (result) {
            if (result->text && *result->text) {
                text = malloc(strlen(result->text) + 1);
                if (text) strcpy(text, result->text);
            }
            SherpaOnnxDestroyOfflineRecognizerResult(result);
        }
        SherpaOnnxDestroyOfflineStream(stream);
    }
    SherpaOnnxDestroyOfflineRecognizer(rec);
    return text;
}
