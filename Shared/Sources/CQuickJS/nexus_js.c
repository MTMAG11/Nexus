#include "nexus_js.h"
#include "quickjs.h"
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int too_long(JSRuntime *rt, void *end) { (void)rt; return clock() > *(clock_t *)end; }

char *nexus_js_call(const char *script, const char *function, const char *text, double from, double to) {
    char *out = NULL;
    JSRuntime *rt = JS_NewRuntime();
    if (!rt) return NULL;
    clock_t end = clock() + 20 * CLOCKS_PER_SEC;
    JS_SetMemoryLimit(rt, 128u << 20);
    JS_SetMaxStackSize(rt, 512 * 1024);
    JS_SetInterruptHandler(rt, too_long, &end);
    JSContext *c = JS_NewContext(rt);
    if (c) {
        JSValue loaded = JS_Eval(c, script, strlen(script), "nexus", JS_EVAL_TYPE_GLOBAL);
        if (!JS_IsException(loaded)) {
            JSValue global = JS_GetGlobalObject(c), f = JS_GetPropertyStr(c, global, function);
            JSValue args[3] = { JS_NewString(c, text), JS_NewFloat64(c, from), JS_NewFloat64(c, to) };
            JSValue r = JS_Call(c, f, global, 3, args);
            if (JS_IsString(r)) {
                const char *s = JS_ToCString(c, r);
                if (s) { size_t n = strlen(s) + 1; out = malloc(n); if (out) memcpy(out, s, n); JS_FreeCString(c, s); }
            }
            JS_FreeValue(c, r);
            for (int i = 0; i < 3; i++) JS_FreeValue(c, args[i]);
            JS_FreeValue(c, f); JS_FreeValue(c, global);
        }
        JS_FreeValue(c, loaded);
        JS_FreeContext(c);
    }
    JS_FreeRuntime(rt);
    return out;
}
void nexus_js_free(char *text) { free(text); }
