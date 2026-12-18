#pragma once
// Mono 16 kHz. Caller owns returned UTF-8 text (free). NULL on error/silence.
char *dm_transcribe(const char *dir, const float *samples, int count);
