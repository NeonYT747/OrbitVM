/*
 * OrbitVM native-backend bridge.
 * Henge declarations are GPL-2.0-or-later; Crate declarations are MPL-2.0.
 */
#ifndef ORBITVM_NATIVE_BACKENDS_H
#define ORBITVM_NATIVE_BACKENDS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "henge-vm.h"
#include "henge-ios-jit.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Exported by Henge's iOS JIT implementation and used by its VM glue. */
HengeDualMapping *henge_ios_jit_get_mapping(void);

typedef void (*ovm_crate_frame_callback)(
    void *context, uint32_t display, const uint8_t *pixels,
    uint32_t width, uint32_t height, uint32_t stride
);
typedef void (*ovm_crate_console_callback)(
    void *context, const uint8_t *bytes, size_t length
);
typedef void (*ovm_crate_state_callback)(
    void *context, int state, int reason
);

typedef struct ovm_crate_callbacks {
    void *context;
    ovm_crate_frame_callback frame;
    ovm_crate_console_callback console;
    ovm_crate_state_callback state;
} ovm_crate_callbacks;

int ovm_crate_start(
    const char *kernel, const char *initrd, const char *disk,
    const char *cmdline, uint32_t cpus, uint64_t memory_bytes,
    const ovm_crate_callbacks *callbacks, char *error, size_t error_length
);
void ovm_crate_stop(void);
int ovm_crate_state(void);
void ovm_crate_display_active(bool active);
void ovm_crate_key(uint16_t linux_keycode, bool down);
void ovm_crate_pointer(uint32_t x, uint32_t y, uint32_t buttons);
void ovm_crate_scroll(int32_t dx, int32_t dy);
size_t ovm_crate_console_write(const uint8_t *bytes, size_t length);

#ifdef __cplusplus
}
#endif
#endif
