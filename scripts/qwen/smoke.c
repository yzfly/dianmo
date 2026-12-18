#include "qwen.h"
#include "c-api.h"
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    float silence[4000] = {0};
    if (dm_transcribe(argv[1], silence, 4000)) return 3;
    const SherpaOnnxWave *wave = SherpaOnnxReadWave(argv[2]);
    if (!wave || wave->sample_rate != 16000) return 4;
    int n = wave->num_samples;
    char *text = dm_transcribe(argv[1], wave->samples, n > 480000 ? 480000 : n);
    SherpaOnnxFreeWave(wave);
    if (!text) return 5;
    puts(text);
    free(text);
    return 0;
}
