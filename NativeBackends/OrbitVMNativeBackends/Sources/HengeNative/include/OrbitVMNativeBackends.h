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

int ovm_crate_start(
    const char *kernel, const char *initrd, const char *disk,
    const char *cmdline, uint32_t cpus, uint64_t memory_bytes,
    char *error, size_t error_length
);
void ovm_crate_stop(void);
int ovm_crate_state(void);
void ovm_crate_display_active(bool active);
void ovm_crate_key(uint16_t linux_keycode, bool down);
void ovm_crate_pointer(uint32_t x, uint32_t y, uint32_t buttons);
void ovm_crate_scroll(int32_t dx, int32_t dy);
size_t ovm_crate_copy_frame(uint8_t *destination, size_t capacity,
                            uint32_t *width, uint32_t *height, uint32_t *stride);

#ifdef __cplusplus
}
#endif
#endif
