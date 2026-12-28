#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/// The engine of Nexus for programs in other languages: Shared/Sources/NexusHost/CInterface.swift. JSON in UTF-8 both ways.
/// `asked` is called on any thread. It returns 0 after giving its answer with nexus_give, 1 for "not there", 2 for a failure (words given the same way).
typedef int32_t (*nexus_asked)(void *context, const char *op, const char *name, const uint8_t *data, int32_t count, void *sink);
void nexus_begin(nexus_asked asked, void *context);
void nexus_give(void *sink, const uint8_t *data, int32_t count);
uint8_t *nexus_call(const uint8_t *message, int32_t length, int32_t *count);
uint8_t *nexus_bridge(const char *home, const uint8_t *message, int32_t length, int32_t *count);
void nexus_free(uint8_t *p);
#ifdef __cplusplus
}
#endif
