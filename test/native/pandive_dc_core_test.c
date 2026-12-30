// Runs native/pandive_dc_core.c over a made-up dive computer and prints the
// JSON it hands to the app. Models and iterators are libdivecomputer's own;
// only the device and its parser are replaced. Built and run by
// dc_core_test.dart.
//
//   core match NAME
//   core download VENDOR PRODUCT FINGERPRINT MAX_DIVES
#include <string.h>

#include <libdivecomputer/device.h>
#include <libdivecomputer/iostream.h>
#include <libdivecomputer/parser.h>

static char wanted_fp[16];

dc_status_t fake_open(dc_device_t **out, dc_context_t *c, dc_descriptor_t *d,
                      dc_iostream_t *io) {
    (void) c; (void) d;
    // What a driver does first: talk to it.
    size_t n = 0;
    unsigned char b[4];
    dc_status_t rc = dc_iostream_write(io, "hi", 2, &n);
    if (rc != DC_STATUS_SUCCESS) return rc;
    // One packet of 3 bytes, read in two goes.
    rc = dc_iostream_read(io, b, 2, &n);
    if (rc != DC_STATUS_SUCCESS || n != 2 || memcmp(b, "ab", 2)) return DC_STATUS_PROTOCOL;
    rc = dc_iostream_read(io, b, 1, &n);
    if (rc != DC_STATUS_SUCCESS || b[0] != 'c') return DC_STATUS_PROTOCOL;
    *out = (dc_device_t *) 1;
    return DC_STATUS_SUCCESS;
}
dc_status_t fake_close(dc_device_t *d) { (void) d; return DC_STATUS_SUCCESS; }
dc_status_t fake_set_events(dc_device_t *d, unsigned int e, dc_event_callback_t cb, void *ud) {
    (void) d; (void) e; (void) cb; (void) ud;
    return DC_STATUS_SUCCESS;
}
dc_status_t fake_set_fingerprint(dc_device_t *d, const unsigned char data[], unsigned int size) {
    (void) d;
    memcpy(wanted_fp, data, size < sizeof(wanted_fp) ? size : sizeof(wanted_fp));
    return DC_STATUS_SUCCESS;
}

// Three dives, newest first; stops at the last one downloaded.
dc_status_t fake_foreach(dc_device_t *d, dc_dive_callback_t cb, void *ud) {
    (void) d;
    static const unsigned char fps[3][2] = {{0xAB, 0x03}, {0xAB, 0x02}, {0xAB, 0x01}};
    for (int i = 0; i < 3; i++) {
        if (memcmp(fps[i], wanted_fp, 2) == 0) break;
        if (!cb(fps[i], 2, fps[i], 2, ud)) break;
    }
    return DC_STATUS_SUCCESS;
}

dc_status_t fake_parser_new(dc_parser_t **out, dc_device_t *d,
                            const unsigned char data[], size_t size) {
    (void) d; (void) data; (void) size;
    *out = (dc_parser_t *) 1;
    return DC_STATUS_SUCCESS;
}
dc_status_t fake_parser_destroy(dc_parser_t *p) { (void) p; return DC_STATUS_SUCCESS; }
dc_status_t fake_get_datetime(dc_parser_t *p, dc_datetime_t *dt) {
    (void) p;
    *dt = (dc_datetime_t) { .year = 2024, .month = 5, .day = 9, .hour = 10, .minute = 3, .second = 7 };
    return DC_STATUS_SUCCESS;
}
dc_status_t fake_get_field(dc_parser_t *p, dc_field_type_t type, unsigned int flags, void *value) {
    (void) p;
    switch (type) {
    case DC_FIELD_DIVETIME: *(unsigned int *) value = 120; return DC_STATUS_SUCCESS;
    case DC_FIELD_MAXDEPTH: *(double *) value = 30.456; return DC_STATUS_SUCCESS;
    case DC_FIELD_GASMIX_COUNT: *(unsigned int *) value = 2; return DC_STATUS_SUCCESS;
    case DC_FIELD_GASMIX:
        ((dc_gasmix_t *) value)->oxygen = flags ? 0.5 : 0.21;
        ((dc_gasmix_t *) value)->helium = 0;
        return DC_STATUS_SUCCESS;
    default: return DC_STATUS_UNSUPPORTED; // no average depth or temperature
    }
}

dc_status_t fake_samples_foreach(dc_parser_t *p, dc_sample_callback_t cb, void *ud) {
    (void) p;
    dc_sample_value_t v;
#define EMIT(type, ...) \
    do { memset(&v, 0, sizeof(v)); __VA_ARGS__; cb(type, &v, ud); } while (0)
    EMIT(DC_SAMPLE_TIME, v.time = 0);
    EMIT(DC_SAMPLE_DEPTH, v.depth = 1.5);
    EMIT(DC_SAMPLE_TEMPERATURE, v.temperature = 18.4);
    EMIT(DC_SAMPLE_GASMIX, v.gasmix = 0);
    EMIT(DC_SAMPLE_DECO, v.deco.type = DC_DECO_NDL; v.deco.time = 50 * 60 + 40);
    EMIT(DC_SAMPLE_TIME, v.time = 60000);
    EMIT(DC_SAMPLE_DEPTH, v.depth = 30.45);
    EMIT(DC_SAMPLE_DECO, v.deco.type = DC_DECO_DECOSTOP; v.deco.depth = 6; v.deco.tts = 7 * 60);
    EMIT(DC_SAMPLE_PPO2, v.ppo2.value = 0.85);
    EMIT(DC_SAMPLE_CNS, v.cns = 0.12);
    EMIT(DC_SAMPLE_PRESSURE, v.pressure.value = 150);
    EMIT(DC_SAMPLE_RBT, v.rbt = 25);
    EMIT(DC_SAMPLE_TIME, v.time = 120000);
    EMIT(DC_SAMPLE_GASMIX, v.gasmix = 1);
#undef EMIT
    return DC_STATUS_SUCCESS;
}

// The code under test, on those fakes.
#define dc_device_open fake_open
#define dc_device_close fake_close
#define dc_device_foreach fake_foreach
#define dc_device_set_fingerprint fake_set_fingerprint
#define dc_device_set_events fake_set_events
#define dc_parser_new fake_parser_new
#define dc_parser_destroy fake_parser_destroy
#define dc_parser_get_datetime fake_get_datetime
#define dc_parser_get_field fake_get_field
#define dc_parser_samples_foreach fake_samples_foreach

#include "../../native/pandive_dc_core.c"

static int silent; // the computer doesn't answer
static int fake_read(void *ud, unsigned char *buf, size_t cap, int timeout_ms) {
    (void) ud; (void) cap; (void) timeout_ms;
    if (silent) return 0;
    memcpy(buf, "abc", 3);
    return 3;
}
static int fake_write(void *ud, const void *data, size_t size) {
    (void) ud; (void) data;
    return size == 2 ? 0 : -1;
}

int main(int argc, char **argv) {
    char *out = NULL;
    if (argc == 3 && strcmp(argv[1], "match") == 0) {
        out = pdc_match_name(argv[2]);
    } else if (argc == 6 && strcmp(argv[1], "download") == 0) {
        silent = getenv("SILENT") != NULL;
        pdc_io_t io = { .read_packet = fake_read, .write = fake_write };
        out = pdc_download(argv[2], argv[3], argv[4], atoi(argv[5]), &io);
    }
    if (!out) return 2;
    fputs(out, stdout);
    free(out);
    return 0;
}
