# Provenance of the binary files in files_to_add/pvr and files_to_add/pvr-gnome

The `.so` files below are binary blobs staged into the Ubuntu GNOME rootfs by
`include/ubuntu_gnome/install_gnome_pvr.sh` and `stage_gnome_assets`.
Files that are byte-identical to the Yocto rootfs are **not** kept in git:
they are copied from the Yocto rootfs at build time (the 10 `libEGL.so`,
`libGLESv2.so`, ... libraries, `dlcsrv_REL`, `/etc/powervr.ini` and
`/etc/udev/rules.d/72-pvr-seat.rules`).

| Tree | File | Size (bytes) | sha256 (first 16) | Status |
| --- | --- | --- | --- | --- |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libPVROCL.so` | 1057480 | `f5060220cf513423` | differs from the Yocto build of the same library |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libVK_IMG.so` | 2841544 | `a3fcda7413fc0ce0` | differs from the Yocto build of the same library |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libVkLayer_window_system_integration.so` | 428992 | `597e5428db19cbd6` | no Yocto equivalent |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libgbm.so.1.0.0` | 96632 | `530b85be82b058df` | differs from the Yocto build of the same library |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libkms.so.1.0.0` | 67408 | `282d0c19dedecbf6` | same size as, but differs from, the Yocto `/usr/lib/libkms.so.1.0.0` |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libpvrWAYLAND_WSEGL.so.3.1.1` | 196760 | `c447883286569be4` | differs from the Yocto build of the same library |
| pvr | `usr/lib/aarch64-linux-gnu/pvr/libwayland-kms.so.0.0.0` | 67640 | `7fb1abfd708d754d` | differs from the Yocto build of the same library |
| pvr | `usr/lib/gbm/libgbm_kms.so.1.0.0` | 95208 | `546720aae8ea7cef` | differs from the Yocto build of the same library |
| pvr-gnome | `usr/lib/aarch64-linux-gnu/pvr/libpvr-gnome-shim.so` | 71784 | `925c772fd9ca0ab8` | built on Ubuntu 24.04 (GCC 13.3.0, aarch64); source not in this repository |
| pvr-gnome | `usr/lib/aarch64-linux-gnu/pvr/librviz-nomsaa.so` | 69648 | `1b47f9287b700ac6` | built on Ubuntu 24.04 (GCC 13.3.0, aarch64); source not in this repository |

## Open items (need a decision from Renesas / the author of the blobs)

- **License**: the redistribution terms of the PowerVR (`pvr/`) libraries are
  not recorded anywhere in this repository. They must be confirmed before
  the repository is published, and the terms added to this file.
- **Origin**: record which package/version these builds of the PowerVR
  libraries come from (they differ from the Yocto builds).
- **Source of the shim libraries** (`pvr-gnome/`): `libpvr-gnome-shim.so`
  (`pvrshim.c`) and `librviz-nomsaa.so` (`rviz_nomsaa.c`) are `LD_PRELOAD`ed
  into gnome-shell and rviz2. Commit their source and the build command, or
  build them during the image build.
