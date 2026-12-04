/*
 * Clean-room Universal 2 AppleSMC CLI for HyperMac (arm64 + x86_64).
 * Supports:
 *   smc -k <4-char-key> -r          Read key value (prints: KEY  [type]  value (bytes ...))
 *   smc -k <4-char-key> -w <hex>    Write raw bytes to key (requires root)
 *   smc -f                          List fan count and RPM metrics
 */

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_WRITE_BYTES 6
#define SMC_CMD_READ_KEYINFO 9

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    uint16_t release;
} SMCKeyData_vers_t;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
} SMCKeyData_pLimitData_t;

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    char dataAttributes;
} SMCKeyData_keyInfo_t;

typedef struct {
    uint32_t key;
    SMCKeyData_vers_t vers;
    SMCKeyData_pLimitData_t pLimitData;
    SMCKeyData_keyInfo_t keyInfo;
    char result;
    char status;
    char data8;
    uint32_t data32;
    unsigned char bytes[32];
} SMCKeyData_t;

static uint32_t str_to_fourcc(const char *s) {
    uint32_t v = 0;
    for (int i = 0; i < 4; i++) {
        v = (v << 8) | (uint8_t)s[i];
    }
    return v;
}

static void fourcc_to_str(uint32_t v, char out[5]) {
    out[0] = (char)((v >> 24) & 0xFF);
    out[1] = (char)((v >> 16) & 0xFF);
    out[2] = (char)((v >> 8) & 0xFF);
    out[3] = (char)(v & 0xFF);
    out[4] = '\0';
}

static io_connect_t smc_open(void) {
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return 0;
    io_connect_t conn = 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    return (kr == KERN_SUCCESS) ? conn : 0;
}

static int smc_call(io_connect_t conn, const SMCKeyData_t *in, SMCKeyData_t *out) {
    size_t out_size = sizeof(SMCKeyData_t);
    memset(out, 0, sizeof(SMCKeyData_t));
    kern_return_t kr = IOConnectCallStructMethod(conn, KERNEL_INDEX_SMC, in, sizeof(SMCKeyData_t), out, &out_size);
    if (kr != KERN_SUCCESS || out->result != 0) return -1;
    return 0;
}

static int smc_read_key(io_connect_t conn, const char *key_str, SMCKeyData_t *out_val, SMCKeyData_keyInfo_t *out_info) {
    if (strlen(key_str) != 4) return -1;
    SMCKeyData_t in, info;
    memset(&in, 0, sizeof(in));
    in.key = str_to_fourcc(key_str);
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (smc_call(conn, &in, &info) != 0) return -1;
    if (info.keyInfo.dataSize == 0 || info.keyInfo.dataSize > 32) return -1;
    *out_info = info.keyInfo;

    memset(&in, 0, sizeof(in));
    in.key = str_to_fourcc(key_str);
    in.keyInfo.dataSize = info.keyInfo.dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    return smc_call(conn, &in, out_val);
}

static int parse_hex(const char *hex, unsigned char *buf, size_t max_len) {
    size_t n = strlen(hex);
    if (n == 0 || (n % 2) != 0 || (n / 2) > max_len) return -1;
    for (size_t i = 0; i < n / 2; i++) {
        unsigned int byte = 0;
        if (sscanf(hex + i * 2, "%2x", &byte) != 1) return -1;
        buf[i] = (unsigned char)byte;
    }
    return (int)(n / 2);
}

static int smc_write_key(io_connect_t conn, const char *key_str, const char *hex_str) {
    if (strlen(key_str) != 4) return -1;
    SMCKeyData_t in, info, out;
    memset(&in, 0, sizeof(in));
    in.key = str_to_fourcc(key_str);
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (smc_call(conn, &in, &info) != 0) return -1;
    uint32_t sz = info.keyInfo.dataSize;
    if (sz == 0 || sz > 32) return -1;

    unsigned char raw[32];
    memset(raw, 0, sizeof(raw));
    int parsed = parse_hex(hex_str, raw, sizeof(raw));
    if (parsed < 0 || (uint32_t)parsed != sz) return -1;

    memset(&in, 0, sizeof(in));
    in.key = str_to_fourcc(key_str);
    in.keyInfo.dataSize = sz;
    in.data8 = SMC_CMD_WRITE_BYTES;
    memcpy(in.bytes, raw, sz);
    return smc_call(conn, &in, &out);
}

static double decode_value(const SMCKeyData_keyInfo_t *info, const unsigned char *b, int *is_float) {
    char t[5];
    fourcc_to_str(info->dataType, t);
    *is_float = 0;
    if (strcmp(t, "flt ") == 0 && info->dataSize == 4) {
        float f = 0;
        memcpy(&f, b, 4);
        *is_float = 1;
        return (double)f;
    }
    if (strcmp(t, "fpe2") == 0 && info->dataSize == 2) {
        uint16_t raw = ((uint16_t)b[0] << 8) | (uint16_t)b[1];
        *is_float = 1;
        return (double)raw / 4.0;
    }
    if (strcmp(t, "sp78") == 0 && info->dataSize == 2) {
        int8_t whole = (int8_t)b[0];
        *is_float = 1;
        return (double)whole + (double)b[1] / 256.0;
    }
    if ((strcmp(t, "ui8 ") == 0 || strcmp(t, "flag") == 0) && info->dataSize >= 1) {
        return (double)b[0];
    }
    if (strcmp(t, "ui16") == 0 && info->dataSize >= 2) {
        return (double)(((uint16_t)b[0] << 8) | (uint16_t)b[1]);
    }
    if (strcmp(t, "ui32") == 0 && info->dataSize >= 4) {
        uint32_t u = ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | (uint32_t)b[3];
        return (double)u;
    }
    return 0.0;
}

static void print_key(const char *key, const SMCKeyData_keyInfo_t *info, const SMCKeyData_t *val) {
    char t[5];
    fourcc_to_str(info->dataType, t);
    int is_flt = 0;
    double num = decode_value(info, val->bytes, &is_flt);
    if (is_flt) {
        printf("  %s  [%s]  %.2f (bytes", key, t, num);
    } else {
        printf("  %s  [%s]  %.0f (bytes", key, t, num);
    }
    for (uint32_t i = 0; i < info->dataSize && i < 32; i++) {
        printf(" %02x", val->bytes[i]);
    }
    printf(")\n");
}

int main(int argc, char **argv) {
    io_connect_t conn = smc_open();
    if (!conn) {
        fprintf(stderr, "Error: could not open AppleSMC\n");
        return 1;
    }

    int rc = 0;
    if (argc == 2 && strcmp(argv[1], "-f") == 0) {
        SMCKeyData_t val;
        SMCKeyData_keyInfo_t info;
        if (smc_read_key(conn, "FNum", &val, &info) != 0) {
            printf("Total fans in system: 0\n");
        } else {
            int n = val.bytes[0];
            printf("Total fans in system: %d\n", n);
            for (int i = 0; i < n && i < 4; i++) {
                char k[5];
                printf("\nFan #%d:\n", i);
                const char *suffixes[] = {"Ac", "Mn", "Mx", "Tg", "Md"};
                for (int s = 0; s < 5; s++) {
                    snprintf(k, sizeof(k), "F%d%s", i, suffixes[s]);
                    if (smc_read_key(conn, k, &val, &info) == 0) {
                        print_key(k, &info, &val);
                    }
                }
            }
        }
    } else if (argc == 4 && strcmp(argv[1], "-k") == 0 && strcmp(argv[3], "-r") == 0) {
        SMCKeyData_t val;
        SMCKeyData_keyInfo_t info;
        if (smc_read_key(conn, argv[2], &val, &info) != 0) {
            printf("  %s  [no data]\n", argv[2]);
            rc = 1;
        } else {
            print_key(argv[2], &info, &val);
        }
    } else if (argc == 5 && strcmp(argv[1], "-k") == 0 && strcmp(argv[3], "-w") == 0) {
        if (smc_write_key(conn, argv[2], argv[4]) != 0) {
            fprintf(stderr, "Error: SMCWriteKey(%s) failed\n", argv[2]);
            rc = 1;
        }
    } else {
        fprintf(stderr, "Usage: %s {-f | -k <KEY> -r | -k <KEY> -w <HEX>}\n", argv[0]);
        rc = 2;
    }

    IOServiceClose(conn);
    return rc;
}

