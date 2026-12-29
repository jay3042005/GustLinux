# Boot image of the Debian release

`init` and `charge-guard` are the start files inside the `boot.img` of the Debian release. The first one loads the touch, storage and power modules, starts the charging guard and hands over to the partition labelled `gustroot`. If that fails it opens a console over USB.

The RAM disk also contains BusyBox, kexec-tools, musl, zlib and xz from [Alpine Linux](https://pkgs.alpinelinux.org/), unchanged. The kernel comes from [`kernel/`](../../kernel/).
