/*
 * OrbitVM's narrow C adapter around Crate's draft 0.1 API.
 * Crate API and engine: MPL-2.0.
 */
#include "OrbitVMNativeBackends.h"
#include <crate.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>

static pthread_mutex_t ovm_crate_lock = PTHREAD_MUTEX_INITIALIZER;
static crate_machine *ovm_machine = NULL;
static ovm_crate_callbacks ovm_callbacks = {0};

static void ovm_error(char *out, size_t length) {
    if (!out || length == 0) return;
    const char *message = crate_last_error();
    snprintf(out, length, "%s", message ? message : "Crate returned an unspecified error.");
}

static void ovm_frame(void *context, uint32_t display, const crate_frame *frame) {
    (void)context;
    if (!frame || !ovm_callbacks.frame || !frame->pixels) return;
    ovm_callbacks.frame(ovm_callbacks.context, display, frame->pixels,
                        frame->width, frame->height, frame->stride);
}

static void ovm_console(void *context, uint32_t console,
                        const uint8_t *bytes, size_t length) {
    (void)context;
    (void)console;
    if (ovm_callbacks.console && bytes && length) {
        ovm_callbacks.console(ovm_callbacks.context, bytes, length);
    }
}

static void ovm_state(void *context, crate_state state, crate_stop_reason reason) {
    (void)context;
    if (ovm_callbacks.state) {
        ovm_callbacks.state(ovm_callbacks.context, (int)state, (int)reason);
    }
}

int ovm_crate_start(const char *kernel, const char *initrd, const char *disk,
                    const char *cmdline, uint32_t cpus, uint64_t memory_bytes,
                    const ovm_crate_callbacks *callbacks, char *error,
                    size_t error_length) {
    if (!kernel || !disk || !cmdline || !callbacks) {
        if (error && error_length) snprintf(error, error_length, "A kernel, disk, command line and callbacks are required.");
        return -1;
    }

    pthread_mutex_lock(&ovm_crate_lock);
    if (ovm_machine) {
        pthread_mutex_unlock(&ovm_crate_lock);
        if (error && error_length) snprintf(error, error_length, "Crate already has a machine in this process.");
        return -1;
    }

    HengeDualMapping *mapping = henge_ios_jit_get_mapping();
    if (!mapping || !mapping->rw_addr || !mapping->rx_addr || mapping->size == 0) {
        pthread_mutex_unlock(&ovm_crate_lock);
        if (error && error_length) snprintf(error, error_length, "No shared JIT region is ready. Enable JIT and try again.");
        return -1;
    }

    crate_config *config = crate_config_new("virt");
    if (!config) {
        pthread_mutex_unlock(&ovm_crate_lock);
        ovm_error(error, error_length);
        return -1;
    }

    crate_status status = crate_config_set_cpu_backend(config, CRATE_CPU_JIT);
    if (status == CRATE_OK) status = crate_config_set_cpus(config, cpus);
    if (status == CRATE_OK) status = crate_config_set_memory(config, memory_bytes);
    if (status == CRATE_OK) status = crate_config_set_jit_region(
        config, mapping->rx_addr, mapping->rw_addr, mapping->size);
    if (status == CRATE_OK) status = crate_config_set_kernel(config, kernel);
    if (status == CRATE_OK && initrd && initrd[0]) status = crate_config_set_initrd(config, initrd);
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

    crate_console_callbacks consoleCallbacks = {
        .size = sizeof(crate_console_callbacks),
        .context = NULL,
        .output = ovm_console,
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
        pthread_mutex_unlock(&ovm_crate_lock);
        ovm_error(error, error_length);
        return (int)status;
    }

    crate_machine *machine = NULL;
    status = crate_machine_create(config, &machine);
    crate_config_free(config);
    if (status != CRATE_OK || !machine) {
        pthread_mutex_unlock(&ovm_crate_lock);
        ovm_error(error, error_length);
        return (int)(status == CRATE_OK ? CRATE_ERR_STATE : status);
    }

    ovm_callbacks = *callbacks;
    ovm_machine = machine;
    status = crate_machine_start(machine);
    if (status != CRATE_OK) {
        ovm_machine = NULL;
        memset(&ovm_callbacks, 0, sizeof(ovm_callbacks));
        crate_machine_free(machine);
        pthread_mutex_unlock(&ovm_crate_lock);
        ovm_error(error, error_length);
        return (int)status;
    }

    pthread_mutex_unlock(&ovm_crate_lock);
    return 0;
}

void ovm_crate_stop(void) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    ovm_machine = NULL;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (!machine) return;

    crate_state state = crate_machine_state(machine);
    if (state == CRATE_STATE_RUNNING || state == CRATE_STATE_PAUSED) {
        (void)crate_machine_kill(machine);
    }
    if (state != CRATE_STATE_CREATED) {
        (void)crate_machine_wait(machine, -1);
    }
    crate_machine_free(machine);

    pthread_mutex_lock(&ovm_crate_lock);
    memset(&ovm_callbacks, 0, sizeof(ovm_callbacks));
    pthread_mutex_unlock(&ovm_crate_lock);
}

int ovm_crate_state(void) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    return machine ? (int)crate_machine_state(machine) : (int)CRATE_STATE_STOPPED;
}

void ovm_crate_display_active(bool active) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (machine) crate_display_set_active(machine, 0, active);
}

void ovm_crate_key(uint16_t code, bool down) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (machine) crate_input_key(machine, code, down);
}

void ovm_crate_pointer(uint32_t x, uint32_t y, uint32_t buttons) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (machine) crate_input_pointer(machine, x, y, buttons);
}

void ovm_crate_scroll(int32_t dx, int32_t dy) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (machine) crate_input_scroll(machine, dx, dy);
}

size_t ovm_crate_console_write(const uint8_t *bytes, size_t length) {
    pthread_mutex_lock(&ovm_crate_lock);
    crate_machine *machine = ovm_machine;
    pthread_mutex_unlock(&ovm_crate_lock);
    if (!machine || !bytes || !length) return 0;
    return crate_console_write(machine, 0, bytes, length);
}
