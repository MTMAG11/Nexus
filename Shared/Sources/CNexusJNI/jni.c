// The same interface for Kotlin (NexusAndroid/app/src/main/java/app/nexus/student/core/Core.kt). Nothing here knows what is said.
#include "nexus.h"
#ifdef __ANDROID__
#include <jni.h>
#include <string.h>

// Swift 6.4's static runtime was built with a newer C++ library than NDK 28 has, and misses one function: the hash that std::unordered_map uses for pointers and texts. It is used
// inside this process only and never stored, so any good hash does. Weak: once the NDK brings its own, that one may win. To be removed with the next NDK (docs/android.md).
__attribute__((weak, visibility("hidden"))) size_t nexus_hash_memory(const void *p, size_t n) __asm__("_ZNSt6__ndk113__hash_memoryEPKvm");
size_t nexus_hash_memory(const void *p, size_t n) {
    const unsigned char *b = p; uint64_t h = 0xcbf29ce484222325ull ^ n;
    for (; n >= 8; n -= 8, b += 8) { uint64_t w; memcpy(&w, b, 8); h = (h ^ w) * 0x9e3779b97f4a7c15ull; h ^= h >> 32; }
    for (; n; n--) h = (h ^ *b++) * 0x100000001b3ull;
    h ^= h >> 33; h *= 0xff51afd7ed558ccdull; return h ^ h >> 33;
}

static JavaVM *vm;
static jobject host;      // core.Host
static jmethodID ask;     // byte[] ask(byte[] op, byte[] name, byte[] data), text in UTF-8: null when it is not there; throws to say it failed

JNIEXPORT jint JNI_OnLoad(JavaVM *v, void *r) { (void)r; vm = v; return JNI_VERSION_1_6; }

static int32_t asked(void *c, const char *op, const char *name, const uint8_t *data, int32_t n, void *sink) {
    (void)c;
    JNIEnv *e = 0; int mine = 0;
    if ((*vm)->GetEnv(vm, (void **)&e, JNI_VERSION_1_6) != JNI_OK) { if ((*vm)->AttachCurrentThread(vm, &e, 0) != JNI_OK) return 2; mine = 1; }
    int32_t out = 2;
    if ((*e)->PushLocalFrame(e, 8) == 0) {
        jbyteArray d = (*e)->NewByteArray(e, n), nm = (*e)->NewByteArray(e, (jsize)strlen(name)), o = (*e)->NewByteArray(e, (jsize)strlen(op));
        if (d && nm && o) {
            if (n > 0) (*e)->SetByteArrayRegion(e, d, 0, n, (const jbyte *)data);
            (*e)->SetByteArrayRegion(e, nm, 0, (jsize)strlen(name), (const jbyte *)name); (*e)->SetByteArrayRegion(e, o, 0, (jsize)strlen(op), (const jbyte *)op);
            jbyteArray r = (jbyteArray)(*e)->CallObjectMethod(e, host, ask, o, nm, d);
            if ((*e)->ExceptionCheck(e)) (*e)->ExceptionClear(e);
            else if (!r) out = 1;
            else { jsize k = (*e)->GetArrayLength(e, r); jbyte *p = (*e)->GetByteArrayElements(e, r, 0); if (p) { nexus_give(sink, (const uint8_t *)p, k); (*e)->ReleaseByteArrayElements(e, r, p, JNI_ABORT); out = 0; } }
        } else (*e)->ExceptionClear(e);
        (*e)->PopLocalFrame(e, 0);
    }
    if (mine) (*vm)->DetachCurrentThread(vm);
    return out;
}

JNIEXPORT void JNICALL Java_app_nexus_student_core_Native_begin(JNIEnv *e, jclass c, jobject h) {
    (void)c;
    if (host) (*e)->DeleteGlobalRef(e, host);
    host = (*e)->NewGlobalRef(e, h); ask = (*e)->GetMethodID(e, (*e)->GetObjectClass(e, h), "ask", "([B[B[B)[B");
    nexus_begin(asked, 0);
}
JNIEXPORT jbyteArray JNICALL Java_app_nexus_student_core_Native_call(JNIEnv *e, jclass c, jbyteArray m) {
    (void)c;
    jsize n = (*e)->GetArrayLength(e, m); jbyte *p = (*e)->GetByteArrayElements(e, m, 0); if (!p) return 0;
    int32_t k = 0; uint8_t *a = nexus_call((const uint8_t *)p, n, &k); (*e)->ReleaseByteArrayElements(e, m, p, JNI_ABORT);
    if (!a) return 0;
    jbyteArray r = (*e)->NewByteArray(e, k); if (r) (*e)->SetByteArrayRegion(e, r, 0, k, (const jbyte *)a);
    nexus_free(a); return r;
}
#endif
