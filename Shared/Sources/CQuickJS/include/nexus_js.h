#ifndef NEXUS_JS_H
#define NEXUS_JS_H
/// Runs `script`, then calls `function(text, from, to)`. The answer when it is a text, to be given back with nexus_js_free; NULL for anything else, an exception among it.
/// Limits: 128 MB and, roughly, 20 seconds.
char *nexus_js_call(const char *script, const char *function, const char *text, double from, double to);
void nexus_js_free(char *text);
#endif
