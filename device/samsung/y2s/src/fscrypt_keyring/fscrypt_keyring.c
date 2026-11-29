/*
 * HyOS990 OrangeFox: creates the "fscrypt" keyring in the session keyring, as Android init does
 * at boot (init/fscrypt_init_extensions.cpp FscryptInstallKeyring, The Android Open Source
 * Project, Apache-2.0). The recovery init does not create it, and the TWRP 12.1 vold
 * (KeyUtil.cpp installProvisioningKey) needs it after installing a v2 fscrypt key: without it the
 * DE key setup failed ("Unable to find device keyring") and CE decryption never started.
 * Run by init.recovery.exynos990.rc before the recovery starts. Copyright (C) 2026 At30c,
 * Apache-2.0.
 */
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/syscall.h>
#include <unistd.h>

#define KEY_SPEC_SESSION_KEYRING (-3)

int main(void) {
    long id = syscall(__NR_keyctl, 10 /* KEYCTL_SEARCH */, KEY_SPEC_SESSION_KEYRING, "keyring",
                      "fscrypt", 0);
    if (id != -1) return 0;
    id = syscall(__NR_add_key, "keyring", "fscrypt", NULL, 0, KEY_SPEC_SESSION_KEYRING);
    if (id == -1) {
        fprintf(stderr, "fscrypt_keyring: add_key failed: %s\n", strerror(errno));
        return 1;
    }
    return 0;
}
