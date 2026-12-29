// SPDX-License-Identifier: GPL-2.0-only
// PID 1 for a prepared POCO C65 root. No USB shell or Android fallback.
#include <nolibc.h>

#define DEVICE "/dev/mmcblk0p59"
#define UEVENT "/sys/class/block/mmcblk0p59/uevent"
#define MODULES "/usr/lib/modules/" RELEASE
#define SYSTEMD "/usr/lib/systemd/systemd"
#define GUARD "/etc/systemd/system/charge-guard.service"
#define ENABLED "/etc/systemd/system/sysinit.target.wants/charge-guard.service"

static void stop(const char *reason)
{
    printf("GustLinux: %s. Disconnect USB. Powering off.\n", reason);
    sleep(4);
    reboot(LINUX_REBOOT_CMD_POWER_OFF);
    for (;;) sleep(60);
}

static int read_at(const char *path, int offset, void *buf, int size)
{
    int fd = open(path, O_RDONLY);
    if (fd < 0) return -1;
    int len = offset && lseek(fd, offset, SEEK_SET) != offset ? -1 : read(fd, buf, size);
    close(fd);
    return len;
}

static int is_root(const char *event, const char *dev)
{
    char status[1024] = {0};
    unsigned char sb[136];
    // ext4: superblock at 1024, magic at 0x38, 16-byte volume label at 0x78.
    return read_at(event, 0, status, sizeof(status)-1) > 0 &&
           strstr(status, "\nPARTNAME=userdata\n") &&
           read_at(dev, 1024, sb, sizeof(sb)) == sizeof(sb) &&
           sb[56] == 0x53 && sb[57] == 0xef &&
           !memcmp(sb+120, "gustroot", sizeof("gustroot"));
}

static int reserved(const char *file)
{
    unsigned char reg[16];
    // The reference bootloader reserves at least 256 MiB for the modem.
    return read_at(file, 0, reg, sizeof(reg)) == sizeof(reg) &&
           !reg[8] && !reg[9] && !reg[10] && !reg[11] && reg[12] >= 0x10;
}

static int ready(void)
{
    char target[128] = {0};
    return !access("/new" SYSTEMD, X_OK) &&
           !access("/new/usr/local/bin/charge-guard", X_OK) &&
           !access("/new" GUARD, R_OK) &&
           readlink("/new" ENABLED, target, sizeof(target)-1) > 0 &&
           (!strcmp(target, GUARD) || !strcmp(target, "../charge-guard.service")) &&
           !access("/new" MODULES "/modules.dep", R_OK) &&
           !access("/new" MODULES "/extra/gust_poweroff.ko", R_OK) &&
           !access("/new" MODULES "/kernel/drivers/input/touchscreen/novatek-nvt-ts-spi.ko", R_OK) &&
           !access("/new/usr/lib/firmware/novatek/gust-nt36528.bin", R_OK);
}

int main(int argc, char **argv)
{
    if (getpid() != 1) {
        // Read-only preflight for image builders, also usable under qemu-aarch64.
        return argc != 4 || !is_root(argv[1], argv[2]) || !reserved(argv[3]);
    }
    if (mount("devtmpfs", "/dev", "devtmpfs", 0, NULL) ||
        mount("sysfs", "/sys", "sysfs", 0, NULL)) stop("device mounts failed");
    int fd = open("/gust_poweroff.ko", O_RDONLY);
    if (fd < 0 || syscall(__NR_finit_module, fd, "", 0)) stop("power driver unavailable");
    close(fd);
    if (!reserved("/sys/firmware/devicetree/base/reserved-memory/mblock-21-md_mem_usage/reg"))
        stop("unexpected modem memory map");
    for (int i = 0; i < 150 && access(DEVICE, F_OK); ++i) msleep(100);
    if (!is_root(UEVENT, DEVICE)) stop("missing userdata/gustroot");
    if (mount(DEVICE, "/new", "ext4", MS_RDONLY | MS_NOATIME, NULL)) stop("cannot mount gustroot");
    if (!ready()) stop("missing systemd, charge guard, firmware or matching modules");
    if (mount(DEVICE, "/new", NULL, MS_REMOUNT | MS_NOATIME, NULL) ||
        mount("/sys", "/new/sys", NULL, MS_MOVE, NULL) ||
        mount("/dev", "/new/dev", NULL, MS_MOVE, NULL) || chdir("/new") ||
        mount(".", "/", NULL, MS_MOVE, NULL) || chroot(".") || chdir("/"))
        stop("cannot switch root");
    char *args[] = { SYSTEMD, NULL };
    char *env[] = { "PATH=/usr/local/bin:/usr/bin:/usr/sbin", NULL };
    execve(SYSTEMD, args, env);
    stop("cannot execute systemd");
    return 1;
}
