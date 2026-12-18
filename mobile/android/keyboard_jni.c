#include <jni.h>
#include <android/asset_manager_jni.h>
#include <stdlib.h>
#include <string.h>
#include "keyboard.h"

typedef struct { Keyboard kb; AAsset *asset; } Session;
#define API(name) JNIEXPORT JNICALL Java_io_yzfly_dianmo_Ime_##name
#define K (&((Session *)(intptr_t)handle)->kb)

jlong API(create)(JNIEnv *env, jobject self, jobject assets) {
    Session *s = calloc(1, sizeof(Session));
    if (!s) return 0;
    s->asset = AAssetManager_open(AAssetManager_fromJava(env, assets), "dict.bin", AASSET_MODE_BUFFER);
    if (s->asset) {
        s->kb.dict = AAsset_getBuffer(s->asset);
        s->kb.size = AAsset_getLength(s->asset);
    }
    return (intptr_t)s;
}
void API(destroy)(JNIEnv *env, jobject self, jlong handle) {
    Session *s = (Session *)(intptr_t)handle;
    if (s->asset) AAsset_close(s->asset);
    free(s);
}
void API(reset)(JNIEnv *env, jobject self, jlong handle, jint mode) {
    dm_reset(K, mode);
}
jint API(press)(JNIEnv *env, jobject self, jlong handle, jstring label, jint index) {
    if (!label) return dm_pick(K, index);
    const char *key = (*env)->GetStringUTFChars(env, label, NULL);
    if (!key) return DM_NONE;
    int action = dm_key(K, key);
    (*env)->ReleaseStringUTFChars(env, label, key);
    return action;
}
jint API(mode)(JNIEnv *env, jobject self, jlong handle) { return K->mode; }
jint API(count)(JNIEnv *env, jobject self, jlong handle) { return K->count; }
jbyteArray API(read)(JNIEnv *env, jobject self, jlong handle, jint index) {
    const char *s = index == -1 ? K->output : index == -2 ? K->raw :
        index < -2 ? dm_row(K, -3-index) : index < K->count ? K->choices[index] : "";
    jbyteArray data = (*env)->NewByteArray(env, strlen(s));
    if (data) (*env)->SetByteArrayRegion(env, data, 0, strlen(s), (const jbyte *)s);
    return data;
}
