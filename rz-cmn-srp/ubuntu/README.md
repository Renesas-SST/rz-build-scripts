# RZ Common System Ubuntu build package

This directory (ubuntu/) provides an organized framework to create Ubuntu-based images (e.g., Ubuntu Core, Ubuntu LXDE, Ubuntu GNOME) for Renesas RZ boards and for the Sparrow Hawk (R-Car V4H SBC) board. The main script acts as a controller that **includes and invokes modular scripts** to perform image creation tasks.

## Top-level directory layout

```
ubuntu/
├── config
│   ├── common
│   ├── ubuntu_core
│   ├── ubuntu_lxde
│   └── ubuntu_gnome
├── config.ini
├── files_to_add
│   ├── pvr
│   └── pvr-gnome
├── docs
│   ├── ubuntu_core
│   ├── ubuntu_lxde
│   └── ubuntu_gnome
├── include
│   ├── common
│   ├── ubuntu_core
│   ├── ubuntu_lxde
│   └── ubuntu_gnome
├── README.md
├── script
│   ├── common
│   ├── ubuntu_core
│   ├── ubuntu_lxde
│   └── ubuntu_gnome
└── setup_ubuntu_environment.sh
``` 

## Organization:

| File                 | Description                                                                                                                                                     |
|----------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| config/       | The folder that holds configuration files for different Ubuntu variants.                                                                                    |
| files_to_add/ | Contains static files staged directly into the rootfs during image assembly (e.g., PowerVR GPU runtime files, GNOME wrappers).                              |
| include/       | Contains scripts related to Ubuntu (e.g., for creating WIC files, packaging the root filesystem, preparing the environment, etc.) |
| docs/             | Contains documentation detailing supported features and usage instructions for each Ubuntu image variant.                                                      |
| script/       | The folder that contains all scripts related to Ubuntu image creation.                                                                                          |
| setup_ubuntu_environment.sh | **Main entry-point script** (acts like a dispatcher/header). It sources and sequences logic from the modular scripts under `script/`. It does **not** build anything by itself.|
| config.ini            | Configuration file that defines key parameters for the Ubuntu image build process, such as the Ubuntu variant, base image, output filenames, and system settings.|
| README.md            | This README (the current document).|

## Ubuntu Image Build Overview

This directory contains the resources necessary to prepare for building Ubuntu images. You may use it from this location or move its contents to another directory of your choice.

To build Ubuntu images with full RZ SoC IP support, you must first manually download the required proprietary components. These files are gated behind click-through license agreements.

> [!IMPORTANT]
> The script `setup_ubuntu_environment.sh` is a helper script that prepares the Ubuntu environment and dependencies. It assists the main build process but does not perform the full build itself, which is handled by the `rz_builder.sh` script.
> Please ensure that you are making this build in an Ubuntu 24.04 OS environment through docker/VM/native-OS installations.

For more details on each Ubuntu image, please refer to its README:
- Ubuntu core: docs/ubuntu_core/README.md
- Ubuntu LXDE: docs/ubuntu_lxde/README.md
- Ubuntu GNOME: docs/ubuntu_gnome/README.md

## User configuration (config.ini)
### User Account Settings

Both Ubuntu Core, Ubuntu LXDE, and Ubuntu GNOME images support setting up a non-root user account via the `config.ini` file. This is necessary because desktop environments like LXDE and GNOME cannot run as the root user.

To configure the default user credentials, edit the following entries in `config.ini`:

```shell
USERNAME=rz
PASSWORD=1
```

> [!IMPORTANT]
> These credentials will be used in the generated image, and are required for login..
> Update them before the build if you require a different user or stronger security.

### Sparrow Hawk (R-Car V4H SBC) components (V4H_BUILD)

The Ubuntu Core, Ubuntu LXDE and Ubuntu GNOME images can be built for the Sparrow Hawk (R-Car V4H SBC) board. The steps that are specific to this board are the PCIe firmware, the PowerVR GPU runtime, libcamera, libpisp and the QoS userspace; Ubuntu GNOME also adds the PowerVR GNOME files. They are controlled by `V4H_BUILD` in `config.ini`:

```shell
V4H_BUILD="auto"
```

| Value | Meaning |
|-------|---------|
| `auto` (default) | The build is treated as a V4H build when a V4H device tree (`r8a779g*.dtb` or `*sparrow-hawk*.dtb`) is found under `boot/` of the Yocto rootfs |
| `1` | Always a V4H build |
| `0` | Never a V4H build |

A failing V4H step stops the build of a V4H image, because the image would silently miss the GPU, camera or firmware support. On any other board it only prints a warning.
