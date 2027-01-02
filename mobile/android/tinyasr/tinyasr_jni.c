#include <jni.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#include "tinyasr.h"

#define JNI(name) Java_com_example_recall_1mobile_TinyAsrNative_##name

static double monotonic_seconds(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (double)now.tv_sec + (double)now.tv_nsec / 1e9;
}

static jbyteArray utf8(JNIEnv *env, const char *text) {
    if (!text) return NULL;
    jsize size = (jsize)strlen(text);
    jbyteArray result = (*env)->NewByteArray(env, size);
    if (result) (*env)->SetByteArrayRegion(env, result, 0, size, (const jbyte *)text);
    return result;
}

JNIEXPORT jlong JNICALL JNI(load)(JNIEnv *env, jobject self, jstring model, jstring vad) {
    const char *model_path = (*env)->GetStringUTFChars(env, model, NULL);
    const char *vad_path = (*env)->GetStringUTFChars(env, vad, NULL);
    char error[256] = {0};
    tinyasr_models *models = NULL;
    if (model_path && vad_path) models = tinyasr_load_file(model_path, vad_path, error, sizeof(error));
    if (model_path) (*env)->ReleaseStringUTFChars(env, model, model_path);
    if (vad_path) (*env)->ReleaseStringUTFChars(env, vad, vad_path);
    return (jlong)(intptr_t)models;
}

JNIEXPORT jlong JNICALL JNI(begin)(JNIEnv *env, jobject self, jlong models, jbyteArray context) {
    tinyasr_session *session = tinyasr_session_new(
        (tinyasr_models *)(intptr_t)models, "en", monotonic_seconds, 0, 0, NULL, 0);
    char names[1025];
    jsize length = context ? (*env)->GetArrayLength(env, context) : 0;
    if (session && length > 0 && length <= 1024) {
        (*env)->GetByteArrayRegion(env, context, 0, length, (jbyte *)names);
        names[length] = '\0';
        tinyasr_session_set_context(session, names, NULL, NULL, 4.0f);
    }
    return (jlong)(intptr_t)session;
}

JNIEXPORT jbyteArray JNICALL JNI(push)(JNIEnv *env, jobject self, jlong session, jshortArray pcm, jint length) {
    jshort samples[1600];
    float audio[1600];
    if (length <= 0 || length > 1600 || length > (*env)->GetArrayLength(env, pcm)) return NULL;
    (*env)->GetShortArrayRegion(env, pcm, 0, length, samples);
    for (int i = 0; i < length; i++) audio[i] = samples[i] / 32768.0f;
    return utf8(env, tinyasr_session_push((tinyasr_session *)(intptr_t)session, audio, length));
}

JNIEXPORT jbyteArray JNICALL JNI(finish)(JNIEnv *env, jobject self, jlong session) {
    return utf8(env, tinyasr_session_finish((tinyasr_session *)(intptr_t)session));
}

JNIEXPORT void JNICALL JNI(end)(JNIEnv *env, jobject self, jlong session) {
    tinyasr_session_free((tinyasr_session *)(intptr_t)session);
}

JNIEXPORT void JNICALL JNI(unload)(JNIEnv *env, jobject self, jlong models) {
    tinyasr_free((tinyasr_models *)(intptr_t)models);
}
