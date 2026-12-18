// Standalone worker. stdin = raw mono signed little-endian PCM, stdout = UTF-8.
#include "qwen.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    static int16_t pcm[16000 * 30];
    static float samples[16000 * 30];
    if (argc != 2) return 2;
    size_t bytes = fread(pcm, 1, sizeof(pcm), stdin);
    if (bytes % 2 || fgetc(stdin) != EOF || ferror(stdin)) return 2;
    for (size_t i = 0; i < bytes / 2; ++i) samples[i] = pcm[i] / 32768.f;
    char *result = dm_transcribe(argv[1], samples, (int)(bytes / 2));
    if (!result) return 1;
    fputs(result, stdout);
    free(result);
    return 0;
}
