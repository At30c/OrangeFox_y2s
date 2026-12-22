/*
 * hyos_slot: the HyOS990 A/B slot table, read and changed from the OrangeFox recovery.
 *
 * The HyOS990 kernel (patch 0001 of the Exynos 9611 series, init/hyos_ab.c) chooses the slot at
 * every boot from the AOSP struct bootloader_control at offset 2048 of misc, and the AOSP boot
 * control HAL of the system (libboot_control) updates it after an OTA. Layout and the
 * SetActiveBootSlot/SetSlotAsUnbootable rules: AOSP bootable/recovery bootloader_message.h and
 * boot_control/libboot_control.cpp (The Android Open Source Project, Apache-2.0).
 *
 *   hyos_slot [status]            the table, the slot the next boot takes and the one the recovery uses
 *   hyos_slot recovery-slot       prints _a or _b: the slot whose partitions the recovery mounts
 *   hyos_slot set-active _a|_b    the slot boots next (priority 15, 6 tries; the other one below 15)
 *   hyos_slot unbootable _a|_b    the slot never boots (priority 0, no tries, not successful);
 *                                 refused when the other slot cannot boot, unless --force
 *   --misc FILE                   another device or file (tests)
 *
 * Copyright (C) 2026 At30c. Apache-2.0.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define DEFAULT_MISC "/dev/block/by-name/misc"
#define TABLE_OFFSET 2048
#define TABLE_SIZE 32
#define TABLE_MAGIC 0x42414342u /* "BCAB" */
#define SLOTS 2
#define ACTIVE_PRIORITY 15
#define ACTIVE_TRIES 6

struct slot {
    unsigned priority, tries, successful;
};

static const char *const suffixes[SLOTS] = { "_a", "_b" };

static uint32_t crc32_le(const uint8_t *p, size_t n)
{
    uint32_t c = 0xffffffffu;

    while (n--) {
        c ^= *p++;
        for (int k = 0; k < 8; k++)
            c = (c >> 1) ^ (0xedb88320u & (0u - (c & 1)));
    }
    return ~c;
}

static uint32_t get32(const uint8_t *p)
{
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static void put32(uint8_t *p, uint32_t v)
{
    p[0] = v;
    p[1] = v >> 8;
    p[2] = v >> 16;
    p[3] = v >> 24;
}

static int table_valid(const uint8_t *raw)
{
    return get32(raw + 4) == TABLE_MAGIC && get32(raw + 28) == crc32_le(raw, 28);
}

static void decode(const uint8_t *raw, struct slot *s)
{
    for (int i = 0; i < SLOTS; i++) {
        uint8_t b = raw[12 + 2 * i];

        s[i].priority = b & 0x0f;
        s[i].tries = b >> 4 & 0x07;
        s[i].successful = b >> 7;
    }
}

/* Only the slot bytes and the CRC change; merge status, verity and reserved bits stay. */
static void encode(uint8_t *raw, const struct slot *s)
{
    for (int i = 0; i < SLOTS; i++)
        raw[12 + 2 * i] = (s[i].priority & 0x0f) | (s[i].tries & 0x07) << 4 |
                          (s[i].successful ? 0x80 : 0);
    put32(raw + 28, crc32_le(raw, 28));
}

static int bootable(const struct slot *s)
{
    return s->priority && (s->successful || s->tries);
}

/* The suffix field: the slot the kernel booted last. */
static int last_booted(const uint8_t *raw)
{
    if (raw[0] == '_' && (raw[1] == 'a' || raw[1] == 'b') && raw[2] == 0)
        return raw[1] - 'a';
    return -1;
}

/* The kernel rule: the bootable slot with the highest priority, _a first on a tie. */
static int next_boot(const struct slot *s)
{
    int best = -1;

    for (int i = 0; i < SLOTS; i++)
        if (bootable(&s[i]) && (best < 0 || s[i].priority > s[best].priority))
            best = i;
    return best;
}

/*
 * The slot the recovery mounts: the last booted slot when it is confirmed; otherwise the confirmed
 * slot with the highest priority, so the old system of an update still on trial (its new slot
 * not confirmed) is what the recovery shows; otherwise the last booted slot, then the next boot.
 */
static int recovery_slot(const uint8_t *raw)
{
    struct slot s[SLOTS];
    int cur, best = -1;

    if (!table_valid(raw))
        return 0;
    decode(raw, s);
    cur = last_booted(raw);
    if (cur >= 0 && bootable(&s[cur]) && s[cur].successful)
        return cur;
    for (int i = 0; i < SLOTS; i++)
        if (bootable(&s[i]) && s[i].successful &&
            (best < 0 || s[i].priority > s[best].priority))
            best = i;
    if (best >= 0)
        return best;
    if (cur >= 0)
        return cur;
    best = next_boot(s);
    return best >= 0 ? best : 0;
}

static int parse_slot(const char *arg)
{
    for (int i = 0; i < SLOTS; i++)
        if (!strcmp(arg, suffixes[i]) || !strcmp(arg, suffixes[i] + 1))
            return i;
    fprintf(stderr, "hyos_slot: unknown slot '%s' (use _a or _b)\n", arg);
    return -1;
}

static int read_table(const char *misc, uint8_t *raw)
{
    int fd = open(misc, O_RDONLY | O_CLOEXEC);
    ssize_t n;

    if (fd < 0) {
        fprintf(stderr, "hyos_slot: cannot open %s: %s\n", misc, strerror(errno));
        return -1;
    }
    n = pread(fd, raw, TABLE_SIZE, TABLE_OFFSET);
    close(fd);
    if (n != TABLE_SIZE) {
        fprintf(stderr, "hyos_slot: cannot read %s at %d\n", misc, TABLE_OFFSET);
        return -1;
    }
    return 0;
}

static int write_table(const char *misc, const uint8_t *raw)
{
    uint8_t back[TABLE_SIZE];
    int fd = open(misc, O_RDWR | O_SYNC | O_CLOEXEC);

    if (fd < 0) {
        fprintf(stderr, "hyos_slot: cannot open %s for writing: %s\n", misc, strerror(errno));
        return -1;
    }
    if (pwrite(fd, raw, TABLE_SIZE, TABLE_OFFSET) != TABLE_SIZE || fsync(fd)) {
        fprintf(stderr, "hyos_slot: cannot write %s: %s\n", misc, strerror(errno));
        close(fd);
        return -1;
    }
    if (pread(fd, back, TABLE_SIZE, TABLE_OFFSET) != TABLE_SIZE || memcmp(back, raw, TABLE_SIZE)) {
        fprintf(stderr, "hyos_slot: %s does not read back what was written\n", misc);
        close(fd);
        return -1;
    }
    close(fd);
    return 0;
}

static void print_hex(const char *label, const uint8_t *raw)
{
    printf("%s", label);
    for (int i = 0; i < TABLE_SIZE; i++)
        printf("%02x", raw[i]);
    printf("\n");
}

static void print_status(const char *misc, const uint8_t *raw)
{
    struct slot s[SLOTS];
    int last, next;

    printf("misc: %s (bootloader_control at offset %d)\n", misc, TABLE_OFFSET);
    if (!table_valid(raw)) {
        printf("table: not valid (magic %08x, CRC %08x, computed %08x); the kernel starts _a and writes a new one\n",
               get32(raw + 4), get32(raw + 28), crc32_le(raw, 28));
        printf("recovery uses: _a\n");
        return;
    }
    decode(raw, s);
    last = last_booted(raw);
    next = next_boot(s);
    printf("table: valid (CRC %08x)\n", get32(raw + 28));
    printf("last booted: %s\n", last >= 0 ? suffixes[last] : "unknown");
    for (int i = 0; i < SLOTS; i++)
        printf("slot %s: priority %u, tries %u, %s, %s\n", suffixes[i], s[i].priority, s[i].tries,
               s[i].successful ? "confirmed" : "not confirmed",
               bootable(&s[i]) ? "bootable" : "not bootable");
    printf("next boot: %s\n", next >= 0 ? suffixes[next] : "none (the kernel reboots to recovery)");
    printf("recovery uses: %s\n", suffixes[recovery_slot(raw)]);
}

static int usage(void)
{
    fprintf(stderr, "usage: hyos_slot [--misc FILE] [status | recovery-slot | set-active _a|_b | "
                    "unbootable _a|_b [--force]]\n");
    return 2;
}

int main(int argc, char **argv)
{
    const char *misc = DEFAULT_MISC, *cmd = "status", *arg = NULL;
    uint8_t raw[TABLE_SIZE], old[TABLE_SIZE];
    struct slot s[SLOTS];
    int force = 0, target, other;

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--misc") && i + 1 < argc)
            misc = argv[++i];
        else if (!strcmp(argv[i], "--force"))
            force = 1;
        else if (!strcmp(cmd, "status") && !arg && argv[i][0] != '-' &&
                 (!strcmp(argv[i], "status") || !strcmp(argv[i], "recovery-slot") ||
                  !strcmp(argv[i], "set-active") || !strcmp(argv[i], "unbootable")))
            cmd = argv[i];
        else if (!arg && argv[i][0] != '-')
            arg = argv[i];
        else
            return usage();
    }
    if (read_table(misc, raw))
        return 1;
    if (!strcmp(cmd, "status")) {
        if (arg)
            return usage();
        print_status(misc, raw);
        return 0;
    }
    if (!strcmp(cmd, "recovery-slot")) {
        if (arg)
            return usage();
        printf("%s\n", suffixes[recovery_slot(raw)]);
        return 0;
    }
    if (!arg || (target = parse_slot(arg)) < 0)
        return usage();
    if (!table_valid(raw)) {
        fprintf(stderr, "hyos_slot: no valid table in %s; boot the system once so the kernel writes one\n", misc);
        return 1;
    }
    other = 1 - target;
    memcpy(old, raw, TABLE_SIZE);
    decode(raw, s);
    if (!strcmp(cmd, "set-active")) {
        if (s[other].priority >= ACTIVE_PRIORITY)
            s[other].priority = ACTIVE_PRIORITY - 1;
        s[target].priority = ACTIVE_PRIORITY;
        s[target].tries = ACTIVE_TRIES;
    } else {
        if (!bootable(&s[other]) && !force) {
            fprintf(stderr, "hyos_slot: slot %s cannot boot either; refusing (add --force)\n", suffixes[other]);
            return 1;
        }
        s[target].priority = 0;
        s[target].tries = 0;
        s[target].successful = 0;
    }
    encode(raw, s);
    if (!memcmp(old, raw, TABLE_SIZE)) {
        printf("nothing to change\n");
        print_status(misc, raw);
        return 0;
    }
    if (write_table(misc, raw))
        return 1;
    print_hex("before: ", old);
    print_hex("after:  ", raw);
    print_status(misc, raw);
    return 0;
}
