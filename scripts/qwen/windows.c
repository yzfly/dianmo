// Single utterance worker. Parent sends 'S' to finish or terminates us to cancel.
// No temporary recording or clipboard. Losing the parent pipe aborts recording.
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "qwen.h"

static short audio[30 * 16000];
static float pcm[30 * 16000];

int main(void) {
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    HWAVEIN mic;
    WAVEFORMATEX format = {WAVE_FORMAT_PCM, 1, 16000, 32000, 2, 16, 0};
    WAVEHDR buf = {0};
    buf.lpData = (LPSTR)audio;
    buf.dwBufferLength = sizeof(audio);
    HANDLE done = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!done || waveInOpen(&mic, WAVE_MAPPER, &format, (DWORD_PTR)done, 0, CALLBACK_EVENT)) return 2;
    if (waveInPrepareHeader(mic, &buf, sizeof(buf)) ||
        waveInAddBuffer(mic, &buf, sizeof(buf)) || waveInStart(mic)) return 2;
    ULONGLONG start = GetTickCount64();
    while (!(buf.dwFlags & WHDR_DONE) && GetTickCount64() - start < 30000) {
        DWORD available = 0;
        if (!PeekNamedPipe(input, NULL, 0, NULL, &available, NULL)) return 3;
        if (available) {
            char cmd;
            DWORD read;
            if (!ReadFile(input, &cmd, 1, &read, NULL) || read != 1 || cmd != 'S') return 3;
            break;
        }
        WaitForSingleObject(done, 35);
    }
    waveInReset(mic);
    waveInUnprepareHeader(mic, &buf, sizeof(buf));
    waveInClose(mic);
    CloseHandle(done);
    int count = buf.dwBytesRecorded / 2;
    for (int i = 0; i < count; i++) pcm[i] = audio[i] / 32768.f;
    char *text = dm_transcribe("model", pcm, count);
    if (!text || strlen(text) > 2048) return 4;
    fputs(text, stdout);
    free(text);
    return 0;
}
