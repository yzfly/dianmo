#include <jni.h>
#include <string.h>
#include <stdlib.h>
#include "qwen.h"

JNIEXPORT jbyteArray JNICALL Java_io_yzfly_dianmo_Voice_decode(
    JNIEnv *env, jclass type, jstring dir, jfloatArray audio, jint count) {
    if (count <= 0 || count > (*env)->GetArrayLength(env, audio)) return NULL;
    const char *path = (*env)->GetStringUTFChars(env, dir, NULL);
    if (!path) return NULL;
    float *pcm = (*env)->GetFloatArrayElements(env, audio, NULL);
    char *text = pcm ? dm_transcribe(path, pcm, count) : NULL;
    if (pcm) (*env)->ReleaseFloatArrayElements(env, audio, pcm, JNI_ABORT);
    (*env)->ReleaseStringUTFChars(env, dir, path);
    if (!text) return NULL;
    jbyteArray result = (*env)->NewByteArray(env, strlen(text));
    if (result) (*env)->SetByteArrayRegion(env, result, 0, strlen(text), (const jbyte *)text);
    free(text);
    return result;
}
