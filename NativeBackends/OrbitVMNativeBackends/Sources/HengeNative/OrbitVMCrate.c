/*
 * OrbitVM's narrow C adapter around Crate's draft 0.1 API.
 * Crate API and engine: MPL-2.0.
 */
#include "OrbitVMNativeBackends.h"
#include <crate.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define OVM_MAX_FRAME_BYTES (64u * 1024u * 1024u)

static pthread_mutex_t ovm_machine_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t ovm_frame_lock = PTHREAD_MUTEX_INITIALIZER;
static crate_machine *ovm_machine = NULL;
static uint8_t *ovm_frame_pixels = NULL;
static size_t ovm_frame_length = 0;
static uint32_t ovm_frame_width = 0;
static uint32_t ovm_frame_height = 0;
static uint32_t ovm_frame_stride = 0;
static _Atomic int ovm_state_value = CRATE_STATE_STOPPED;

static void ovm_error(char *out, size_t length) {
    if (!out || length == 0) return;
    const char *message = crate_last_error();
    snprintf(out, length, "%s", message ? message : "Crate returned an unspecified error.");
}

static void ovm_frame(void *context, uint32_t display, const crate_frame *frame) {
    (void)context;
    (void)display;
    if (!frame || !frame->pixels || !frame->width || !frame->height ||
        frame->stride < frame->width * 4u) return;

    size_t length = (size_t)frame->stride * frame->height;
    if (length == 0 || length > OVM_MAX_FRAME_BYTES) return;

    pthread_mutex_lock(&ovm_frame_lock);
    if (ovm_frame_length != length) {
        uint8_t *replacement = (uint8_t *)realloc(ovm_frame_pixels, length);
        if (!replacement) {
            pthread_mutex_unlock(&ovm_frame_lock);
            return;
        }
        ovm_frame_pixels = replacement;
        ovm_frame_length = length;
    }
    memcpy(ovm_frame_pixels, frame->pixels, length);
    ovm_frame_width = frame->width;
    ovm_frame_height = frame->height;
    ovm_frame_stride = frame->stride;
    pthread_mutex_unlock(&ovm_frame_lock);
}

static void ovm_state(void *context, crate_state state, crate_stop_reason reason) {
    (void)context;
    (void)reason;
    atomic_store_explicit(&ovm_state_value, (int)state, memory_order_release);
}

int ovm_crate_start(const char *kernel, const char *initrd, const char *disk,
                    const char *cmdline, uint32_t cpus, uint64_t memory_bytes,
                    char *error, size_t error_length) {
    if (!kernel || !disk || !cmdline || cpus == 0 || memory_bytes == 0) {
        if (error && error_length) snprintf(error, error_length,
            "A kernel, disk, command line, CPU count and memory size are required.");
        return -1;
    }

    pthread_mutex_lock(&ovm_machine_lock);
    if (ovm_machine) {
        pthread_mutex_unlock(&ovm_machine_lock);
        if (error && error_length) snprintf(error, error_length,
            "Crate already has a machine in this process.");
        return -1;
    }

    HengeDualMapping *mapping = henge_ios_jit_get_mapping();
    if (!mapping || !mapping->rw_addr || !mapping->rx_addr || mapping->size == 0) {
        pthread_mutex_unlock(&ovm_machine_lock);
        if (error && error_length) snprintf(error, error_length,
            "No shared JIT region is ready. Enable JIT and try again.");
        return -1;
    }

    crate_config *config = crate_config_new("virt");
    if (!config) {
        pthread_mutex_unlock(&ovm_machine_lock);
        ovm_error(error, error_length);
        return -1;
    }

    crate_status status = crate_config_set_cpu_backend(config, CRATE_CPU_JIT);
    if (status == CRATE_OK) status = crate_config_set_cpus(config, cpus);
    if (status == CRATE_OK) status = crate_config_set_memory(config, memory_bytes);
    if (status == CRATE_OK) status = crate_config_set_jit_region(
        config, mapping->rx_addr, mapping->rw_addr, mapping->size);
    if (status == CRATE_OK) status = crate_config_set_kernel(config, kernel);
    if (status == CRATE_OK && initrd && initrd[0])
        status = crate_config_set_initrd(config, initrd);
    if (status == CRATE_OK) status = crate_config_set_cmdline(config, cmdline);
    if (status == CRATE_OK) status = crate_config_add_disk(config, disk, 0);

    uint32_t display = 0;
    crate_display_callbacks displayCallbacks = {
        .size = sizeof(crate_display_callbacks),
        .context = NULL,
        .frame = ovm_frame
    };
    if (status == CRATE_OK) status = crate_config_add_display(
        config, CRATE_GPU_VENUS, &displayCallbacks, &display);

    crate_display_mode modes[] = {
        { .width = 1280, .height = 800 },
        { .width = 1024, .height = 768 },
        { .width = 1920, .height = 1080 }
    };
    if (status == CRATE_OK) status = crate_config_set_display_modes(
        config, display, modes, sizeof(modes) / sizeof(modes[0]));

    crate_console_callbacks consoleCallbacks = {
        .size = sizeof(crate_console_callbacks),
        .context = NULL,
        .output = NULL,
        .input_ready = NULL
    };
    if (status == CRATE_OK) status = crate_config_add_console(
        config, CRATE_CONSOLE_SERIAL, &consoleCallbacks, NULL);
    if (status == CRATE_OK) status = crate_config_add_input(
        config, CRATE_INPUT_KEYBOARD | CRATE_INPUT_TABLET);
    if (status == CRATE_OK) status = crate_config_add_network(config, NULL);
    if (status == CRATE_OK) status = crate_config_set_state_callback(
        config, ovm_state, NULL);

    if (status != CRATE_OK) {
        crate_config_free(config);
        pthread_mutex_unlock(&ovm_machine_lock);
        ovm_error(error, error_length);
        return (int)status;
    }

    crate_machine *machine = NULL;
    status = crate_machine_create(config, &machine);
    crate_config_free(config);
    if (status != CRATE_OK || !machine) {
        pthread_mutex_unlock(&ovm_machine_lock);
        ovm_error(error, error_length);
        return (int)(status == CRATE_OK ? CRATE_ERR_STATE : status);
    }

    ovm_machine = machine;
    atomic_store_explicit(&ovm_state_value, (int)CRATE_STATE_CREATED, memory_order_release);
    status = crate_machine_start(machine);
    if (status != CRATE_OK) {
        ovm_machine = NULL;
        crate_machine_free(machine);
        pthread_mutex_unlock(&ovm_machine_lock);
        ovm_error(error, error_length);
        return (int)status;
    }
    atomic_store_explicit(&ovm_state_value, (int)crate_machine_state(machine), memory_order_release);
    crate_display_set_active(machine, display, true);

    pthread_mutex_unlock(&ovm_machine_lock);
    return 0;
}

void ovm_crate_stop(void) {
    pthread_mutex_lock(&ovm_machine_lock);
    crate_machine *machine = ovm_machine;
    ovm_machine = NULL;
    pthread_mutex_unlock(&ovm_machine_lock);
    if (!machine) return;

    crate_state state = crate_machine_state(machine);
    if (state == CRATE_STATE_RUNNING || state == CRATE_STATE_PAUSED) {
        (void)crate_machine_kill(machine);
    }
    if (state != CRATE_STATE_CREATED) {
        (void)crate_machine_wait(machine, -1);
    }
    crate_machine_free(machine);
    atomic_store_explicit(&ovm_state_value, (int)CRATE_STATE_STOPPED, memory_order_release);

    pthread_mutex_lock(&ovm_frame_lock);
    free(ovm_frame_pixels);
    ovm_frame_pixels = NULL;
    ovm_frame_length = 0;
    ovm_frame_width = ovm_frame_height = ovm_frame_stride = 0;
    pthread_mutex_unlock(&ovm_frame_lock);
}

int ovm_crate_state(void) {
    return atomic_load_explicit(&ovm_state_value, memory_order_acquire);
}

void ovm_crate_display_active(bool active) {
    pthread_mutex_lock(&ovm_machine_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_machine_lock);
    if (machine) crate_display_set_active(machine, 0, active);
}

void ovm_crate_key(uint16_t code, bool down) {
    pthread_mutex_lock(&ovm_machine_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_machine_lock);
    if (machine) crate_input_key(machine, code, down);
}

void ovm_crate_pointer(uint32_t x, uint32_t y, uint32_t buttons) {
    pthread_mutex_lock(&ovm_machine_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_machine_lock);
    if (machine) crate_input_pointer(machine, x, y, buttons);
}

void ovm_crate_scroll(int32_t dx, int32_t dy) {
    pthread_mutex_lock(&ovm_machine_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_machine_lock);
    if (machine) crate_input_scroll(machine, dx, dy);
}

size_t ovm_crate_copy_frame(uint8_t *destination, size_t capacity,
                            uint32_t *width, uint32_t *height, uint32_t *stride) {
    pthread_mutex_lock(&ovm_frame_lock);
    size_t length = ovm_frame_length;
    if (width) *width = ovm_frame_width;
    if (height) *height = ovm_frame_height;
    if (stride) *stride = ovm_frame_stride;
    if (destination && capacity >= length && length > 0) {
        memcpy(destination, ovm_frame_pixels, length);
    }
    pthread_mutex_unlock(&ovm_frame_lock);
    return length;
}
