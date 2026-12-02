# Ubuntu LXDE System development on RZ boards #
This is the quick startup guide for RZ boards to develop on Ubuntu LXDE (with Desktop environment support).

The following sections will describe how to build this custom Ubuntu LXDE image and set up the development environment for all supported RZ boards.

## Status
This is a Custom Ubuntu LXDE release of the RZ development product for **RZ/G2L-SBC**, **RZ/G2L-EVK**, **RZ/V2L-EVK** and **RZ/V2H-EVK**.

This release provides the following features:

**Audacity**
- Powerful audio editing software for recording and editing sound files.

**CSI (Camera Serial Interface)**
- High-speed interface for connecting cameras to devices, enabling the capture of high-quality video and images.

**VLC Media Player**
- Versatile media player capable of playing a wide range of audio and video formats.

**Default Web Browser**
- Lightweight browser providing essential features for internet browsing on Ubuntu LXDE.

**Wifi**
- On-board Wireless Modules enabled (supporting Wi-Fi only) for internet connectivity.

**Bluetooth**
- Generic USB Bluetooth framework supported for connecting Bluetooth devices.

**Additional Features**
- Custom Ubuntu LXDE build scripts for easy setup and deployment.
- Verified Linux Package (VLP) Yocto build support
- Linux BSP functionality (pinned to the 6.18 baseline per platform)
- Codec libraries supported.
- 40 IO expansion interfaces supported for hardware connectivity.
- On-board Audio Codec with Stereo Jack Analog Audio IO.
- MIPI DSI and MIPI CSI-2 enabled for display and camera support.
- Bootloader with U-Boot Fastboot UDP enabled for fast booting.
- Package Management using APT and DPKG.
- Docker Installation Support.

## Porting the Ubuntu File System
### Introduction of Ubuntu
Ubuntu-base is the minimum file system officially built by Ubuntu, which includes the Debian package manager. The size of the base package is usually only tens of megabytes, behind which there is the entire ubuntu software repository support. Ubuntu software generally has good stability. Based on Ubuntu-base, Linux software can be installed on demand, with deep customization capabilities, and it is commonly used for embedded rootfs construction.

Several common methods for building embedded file systems include busybox, yocto and buildroot. But Ubuntu offers a convenient and powerful package management system with strong community support, allowing for the installation of new software packages directly through apt-get install. This article describes how to build a complete Ubuntu system based on Ubuntu-base. Ubuntu supports many architectures such as arm, X86, powerpc, ppc, and more. This article is mainly focusing on building a complete ubuntu system based on arm as an example.

Before running the build script, please ensure that this source belongs to a regular user (not root or a privileged user), and the user executing this must have sudo/root privileges.

The `config.ini` file is used for configuring the script that builds an Ubuntu image for ARM systems. It includes essential parameters for partition sizes, the Ubuntu base file, and other configurations needed to create the rootfs and wic image. Here are the parameters that need to be configured before starting the script:
- **UBUNTU_TYPE**: Type of target Ubuntu. Available types are "**CORE**", "**LXDE**", and "**ALL**". The "ALL" option will build all Ubuntu types.
- **CLEAN_ALL**: Set to 0 to keep the current build (not recommended).
- **BOOT_SIZE_MB**: Size of the boot partition in MB. It should be larger than 100 MB.
- **WIC_ROOTFS_PARTITION_OVERHEAD_FACTOR**: Overhead factor for the rootfs partition in WIC. Default is 1.3 (30%) is a common default for WIC. Use 1.0 to disable overhead.
- **ROOTFS_INTERNAL_FREE_SPACE_MB**: Default extra *free* space to add *inside* the root filesystem (in MB). This space is available to the user/system after booting.
- **renesas_ubuntu_input_name**: Input rootfs (contains Qt libraries, bootloader, kernel, etc. - generated from Yocto) file name.
- **UBUNTU_BASE_URL**: The primary url to use for landing at the download page.
- **UBUNTU_BASE_URL_FILE_PATTERN**: The regex pattern used to filter out the requisite image file from the download page.
- **UBUNTU_BASE_FILE_PATTERN**: The file pattern used by the offline fallback. When the release page cannot be read (`UBUNTU_LATEST_IMAGE` is empty), the newest matching archive in `DOWNLOAD_DIR` is used instead of downloading. It's passed on to a `find` command.
- **UBUNTU_LATEST_IMAGE**: A composite variable that automatically determines the image to download from those available at release page.
- **DOWNLOAD_DIR**: Specify the path to place the downloaded cdimage archive. DOWNLOAD_DIR can be set here but will default to './' during execution if left empty here.
- **LOCAL_FILE**: Short hand variable that points to where the previous cdimage archive might be present.

- **OUTPUT_ROOTFS**: The output file name for the rootfs.
- **OUTPUT_WIC**: The output file name for the wic image.
- **TIME_ZONE_AREA**: The time zone area (e.g., "Asia").
- **TIME_ZONE_CITY**: The time zone city (e.g., "Ho_Chi_Minh").
- **IS_WESTON_ENABLE**: Set to 0 to disable Weston compositor.
- **USERNAME**: The default username for logging into the system (e.g., "root"). This account is used for user login during system access.
- **PASSWORD**: The password associated with the default USERNAME (e.g., "1"). This password is required to authenticate the user during login.

> :memo: **Note:** Host PC with Ubuntu 24.04 is recommended for the build. Prepare environment for building package and local build environment.

Here are the packages preinstalled after running the script:

| **Category**                     | **Package(s)**                                                                    |
|----------------------------------|-----------------------------------------------------------------------------------|
| **Basic Packages**               | dialog, rsyslog, systemd, avahi-daemon, avahi-utils, udhcpc, ssh, vim, net-tools, ethtool, ifupdown, iputils-ping, htop, tree, lrzsz, gpiod, wpasupplicant, kmod, iw, usbutils, memtester, alsa-utils, ufw, sudo,           |
| **Wifi & Bluetooth Controllers** | bluez, connman, network-manager, rfkill, dbus-x11, apt-utils, libssl-dev                          |
| **Audio and Video Support**      | v4l-utils, ubuntu-restricted-extras, audacity, vlc                                |
| **Desktop Environment and Browser** | xinit, lxde, lightdm, xserver-xorg, epiphany-browser, xine-ui, onboard   |


### Hierarchy

```
ubuntu/
├── config
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── config.ini
├── docs
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── include
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── README.md
├── script
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
└── setup_ubuntu_environment.sh
```

**Output folder outline and build process:**

The image build is controlled by the main build script `rz_builder.sh` located at the root of the repository. Running this script initiates the complete build process, producing the output images and root filesystem archives as shown below.

To build the Ubuntu LXDE image, run the main build script with the following command:

```shell
IMAGE=ubuntu-lxde ./rz_builder.sh build
```

```
ubuntu/
├── config
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── config.ini                                    <---- User configuration
├── docs
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── include
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
├── README.md                                     <---- The main README
├── renesas-ubuntu.tar.bz2                        <---- Roofs that generated by yocto
├── setup_ubuntu_environment.sh                   <---- Setup environment for main build script
├── script
│   ├── common
│   ├── ubuntu_core
│   └── ubuntu_lxde
└── ubuntu-base-24.04.<version>-base-arm64.tar.gz

yocto_rzcmn_board/build/tmp/deploy/images/<machine_name>/target/images
├── rootfs
|   └── ubuntu-lxde-image.tar.bz2               <---- Output compressed rootfs
└──  ubuntu-lxde-image.wic.gz                   <---- Output compressed WIC
```

**Note on ubuntu base version**: By default, the scripts fetch the latest available 24.04 point release at build time.

### U-boot environment
For more information about the U-Boot environment configuration, please refer to the original documentation provided in the [Renesas-SST/meta-renesas](https://github.com/Renesas-SST/meta-renesas/blob/styhead/rz-cmn/recipes-docs/rz-cmn-readme/files/README.md) layer.

### Introduction of LXDE

LXDE is a lightweight and rapid desktop environment. It is designed to be user-friendly and take up few resources while keeping resource usage low.LXDE uses less memory and CPU to present as feature-rich desktop environment as possible. Unlike other desktop environments, LXDE strives to be a modular desktop environment so that each component can be used independently. This allows porting LXDE to different distributions and platforms more easily.

LXDE contains several core components that can be used in desktop environments to manage the entire system resources. The main components are listed below:

- LXPanel: This is LXDE's panel system, similar to GNOME's GNOME Panel or KDE's Kicker. it provides rapid access to applications, system tools, folders and the clipboard.

- LXSession: This is the LXDE session manager, which is responsible for starting and terminating the LXDE desktop environment.

- LXDE-OpenBox: This is a window editor that provides window layout and navigation.LXDE uses OpenBox as its default window editor.

- PCManFM: This is a lightweight file editor that provides file and folder browsing, copying, moving, deleting, etc.

In addition to these core components, LXDE has some other auxiliary tools, such as LXAppearance (for changing themes and logos), LXTask (task manager) and so on.

## Features on Ubuntu LXDE

### LXDE session

The LXDE desktop environment is enabled by default:

- Upon logging in for the first time, the system will automatically use LXDE as the desktop environment.
- No manual selection is required, ensuring a seamless user experience.

This default setting ensures that users immediately benefit from the lightweight and responsive features of LXDE without any additional configuration.

### Audacity

**Audacity** is a free, open-source, cross-platform audio software that is used for recording, editing, and producing audio. It allows users to capture live audio, convert tapes and records into digital recordings, and edit audio files in a variety of formats. Audacity is widely used for tasks such as podcasting, music production, and audio analysis due to its user-friendly interface and powerful editing tools. It supports multi-track editing, numerous audio effects, and plugins, making it a popular choice for both amateurs and professionals.

  <img src="Pictures/audacity.png" alt="Audacity" width="700" />

To properly configure Audacity for the system:
1.	In Audacity, click **Audio Setup** in the top-right corner, then select **Audio Settings**.

2.	In the window that opens, set both the **Playback** and **Recording Device** to the appropriate sound card for the current board in use (e.g., for the RZG2L-SBC, select the corresponding device).
  <img src="Pictures/audio_settings.png" alt="Audio Settings" width="700" />

3.	Set the **Project Sample Rate** and **Default Sample Rate** in Edit -> Preference to 48000 Hz to match the hardware's requirements.

4.	If recording or playback issues persist after applying the above configurations, consider increasing the **Buffer Length** in Edit -> Preferences to a value greater than the default of 100 ms (10000 ms is recommended).

**Note:** The **Buffer Length** specifies the amount of audio data processed by the system during each read. Increasing the buffer size can give the system more time to process audio data, which may help **reduce glitches, latency, or dropout** — particularly on embedded devices, systems under high load, or with less optimized drivers.

Click OK to save the settings. Then, click the red circle button to begin recording. 

To export as MP3, follow the steps in the images below.
  <img src="Pictures/save_audio_0.png" alt="Audacity" width="700" />

Then we can fill metadata for the audio :

  <img src="Pictures/save_audio_1.png" alt="Audacity" width="700" />

Now, we can rename the audio file that has just been recorded. For example, I will choose `song.mp3`. After that, select the directory and click **Save** to store the audio file.

  <img src="Pictures/save_audio_2.png" alt="Audacity" width="700" />

### VLC Media Player
**VLC Media Player** is a free and open-source multimedia player that supports a wide range of audio and video formats. To play music, simply open VLC and follow these steps:

1. Launch **VLC Media Player**.
  <img src="Pictures/vlc.png" alt="VLC" width="700" />
2. Click on **Media** in the top menu, then select **Open File**.
  <img src="Pictures/vlc_open_0.png" alt="VLC" width="700" />
3. Browse to the location of mp3/mp4 file, select it, and click **Open** to start playing.
  <img src="Pictures/vlc_open_1.png" alt="VLC" width="700" />
  <img src="Pictures/vlc_video_1.png" alt="VLC" width="700" />
4. Now, the media can be played using **VLC**.
  <img src="Pictures/vlc_open_2.png" alt="VLC" width="700" />
  <img src="Pictures/vlc_video.png" alt="VLC" width="700" />

### Using CSI Camera with VLC
#### Introduction to CSI (Camera Serial Interface)
CSI (Camera Serial Interface) is an interface standard used to connect cameras to a device, commonly used in embedded systems like Raspberry Pi and other single-board computers. It allows for high-speed data transfer between the camera and the system, enabling the capture of high-quality video and images.

#### How to Use CSI Camera with VLC
You can use VLC Media Player to capture and view live video from a CSI camera. Here's how you can do it:

1. **Connect the Camera**: Make sure your CSI camera is connected to the CSI port on your device.

2. **Open VLC Media Player**:
   - Launch **VLC** from the application menu.

  <img src="Pictures/csi_0.png" alt="CSI" width="700" />

3. **Open Capture Device**:
   - In VLC, click on the **Media** menu and select **Open Capture Device...**.
   - In the **Capture Device** tab, choose **Video device name** that corresponds to your CSI camera (it might be listed as `/dev/video0` or something similar).

  <img src="Pictures/csi_1.png" alt="CSI" width="700" />

4. **Configure the Capture Settings**:
   - Choose the desired video format (e.g., MJPEG or YUY2) and resolution (e.g., 640x480, 1280x720) based on your camera capabilities.

5. **Click Play**:
   - Once you've selected the correct capture device and settings, click **Play** to start viewing the live video feed from your CSI camera.

  <img src="Pictures/csi_2.png" alt="CSI" width="700" />

Now you should be able to see live video from your CSI camera in VLC.

> **Sparrow-Hawk (R-Car V4H):** the steps above do not apply to this board. Use Camshark as described in the next section.

#### Sparrow-Hawk (R-Car V4H): Raspberry Pi Camera V2 / V3 with Camshark
On Sparrow-Hawk the camera is not a plain V4L2 capture device: the picture goes through `sensor -> CSI-2 -> ISP -> VIN`, the links are fixed, and libcamera configures and debayers the pipeline in user space. VLC **Open Capture Device** cannot show it. Use **Camshark**, which runs on a Linux host and controls the camera on the board over SSH.

| Camera | Sensor | Connector |
| ------ | ------ | --------- |
| Pi Camera V2 | IMX219 | J1 |
| Pi Camera V3 | IMX708 | J2 |

1. **Enable the camera overlay.** Boot through `run mmc_do_boot` so that the DTB and the overlays are loaded from the SD card. Set the line of your connector and sensor to `1` (or `yes`) in `uEnv.txt` on the boot partition and reboot. Nothing is enabled by default.

   ```ini
   enable_overlay_csi_j1_imx219=1
   #enable_overlay_csi_j2_imx219=1
   #enable_overlay_csi_j1_imx708=1
   #enable_overlay_csi_j2_imx708=1
   ```

   - Enable only the overlay of a connector that has a camera fitted. With the J1 and J2 IMX708 overlays enabled and J2 empty, the IMX708 on J2 failed to probe (`failed to read chip id ... error -5`), the `rcar-vin` driver did not register and there was no `/dev/media*` device.
   - The flag `enable_overlay_csi_j1_imx708` needs a U-Boot that has the change "rz-cmn: recognize the Sparrow-Hawk J1 IMX708 overlay flag". Without it, add the file at the U-Boot prompt (do not use `env default -a`):

     ```
     => run envboot
     => setenv fdt_extra_overlays "sparrow-hawk-1.0-cru-csi-j1-imx708.dtbo"
     => run prodsdboot
     ```

   - Do not apply the same overlay twice. If the U-Boot log already shows `Applying DT overlay: sparrow-hawk-1.0-cru-csi-j2-imx708.dtbo`, do not add that file to `fdt_extra_overlays`.

2. **Check the camera on the board.** `cam -l` must list the camera before you start Camshark:

   ```bash
   cam -l
   ls -l /dev/media0 /dev/video*
   media-ctl -d /dev/media0 -p
   ```

   The camera name is the path in parentheses printed by `cam -l`; the numeric order can change. Do not run `media-ctl -r` on this board.

3. **Start Camshark on the host:**

   ```bash
   DISPLAY=:0 XAUTHORITY=<HOME>/.Xauthority camshark -v --no-tunnel -t 20 root@<BOARD_IP>
   ```

   In the Camshark window: select IMX219 or IMX708 from the camera list, select a viewfinder/profile configuration, start the stream, and stop it before switching to the other camera.

**Notes**
- The Camshark server that Camshark uploads to the board needs the libcamera **Python binding**. If it stops with `ModuleNotFoundError: No module named 'libcamera'`, the board does not have it: check with `python3 -c "import libcamera"`.
- Only one program can use a camera at a time. Stop the Camshark stream and close Camshark before you run another libcamera application. A stale server can be stopped from the board console with `pkill -f camshark_server.pyz`.

### Default Web Browser

Ubuntu LXDE comes with a default web browser pre-installed. This browser provides essential features for browsing the internet and is lightweight, making it suitable for low-resource systems.

  <img src="Pictures/web_2.png" alt="Browser" width="700" />

### LXTerminal

**LXTerminal** is a VTE-based terminal emulator with support for multiple tabs. It is completely desktop-independent and does not have any unnecessary dependencies. In order to reduce memory usage and increase the performance, all instances of the terminal share a single process.

#### Features:
- Lightweight and fast terminal emulator.
- Supports multiple tabs.
- Desktop-independent, reducing resource consumption.
- Optimized for performance with a single shared process for all instances.

**Example Usage**: Monitor Swap Memory with `htop` while browsing `renesas.com`

  <img src="Pictures/web_lxterm_htop.png" alt="lxterminal" width="700" />

### Ethernet

Ethernet, also known as a wired network, is a widely used method to connect a device to a Local Area Network (LAN) or the internet using physical cables. On Ubuntu LXDE, connecting to an Ethernet network can be easily done through the **Network Manager**, a powerful and user-friendly network management tool.

Follow these simple steps to connect to an Ethernet network using the Network Manager UI:

1. **Open the Network Manager**:
   - At the bottom-right corner of the screen, click on the **network icon**, choose `Edit connection...`.

  <img src="Pictures/eth.png" alt="Ethernet" width="700" />

2. **Choose Your Ethernet Network**:
   - In the Network Manager menu, you should see **Wired Networks** listed. Simply click on your Ethernet connection, or manually configure it as described below (if not automatically connected).

  <img src="Pictures/eth_1.png" alt="Ethernet" width="700" />

3. **Configure the Connection**:
   - If the connection is not automatically established, you can configure network settings such as IP addresses, DNS servers, etc.

  <img src="Pictures/eth_2.png" alt="Ethernet" width="700" />
  <img src="Pictures/eth_3.png" alt="Ethernet" width="700" />

4. **Connect**:
   - Once the connection settings are confirmed, your Ethernet connection should be ready to use. You will see the network icon change to indicate a successful connection.

### Wifi
Ubuntu LXDE provides an easy way to connect to WiFi networks. Follow these simple steps to get connected:
1. **Click on the Network Icon**: In the lower-right corner of the screen, you will find the network icon. Click on this icon.
2. **Choose Your WiFi Network**: A list of available WiFi networks will appear. Find and click on your desired WiFi network from the list.

  <img src="Pictures/wifi_0.png" alt="Wifi" width="700" />

3. **Enter the Password**: After selecting the network, a prompt will appear asking for the WiFi password. Type in the password and click **Connect**.
4. **Connected**: Once the password is verified, your system will be cnnected to the WiFi network.

### Bluetooth

Ubuntu LXDE provides an easy way to connect to Bluetooth devices. Follow these simple steps to get connected:
1. **Click on the Bluetooth Icon**: In the lower-right corner of the screen, you will find the Bluetooth icon (usually a "B" symbol). Click on this icon, chosse `Devices..`.

  <img src="Pictures/bluetooth_0.png" alt="Bluetooth" width="700" />
   
2. **Turn On Bluetooth**: If Bluetooth is not already enabled, you may need to turn it on by clicking the **"Turn Bluetooth On"** option.

3. **Search for Device**: Choose Adapter, Search to get a list of available devices.

  <img src="Pictures/bluetooth_1.png" alt="Bluetooth" width="700" />

4. **Select Your Device**: A list of available Bluetooth devices will appear. Find and click on the device you wish to connect to.

  <img src="Pictures/bluetooth_2.png" alt="Bluetooth" width="700" />
  <img src="Pictures/bluetooth_3.png" alt="Bluetooth" width="700" />

5. **Pair the Device**: If prompted, confirm the pairing request and enter the required pairing code or PIN if necessary. After confirming, the devices will be paired.

  <img src="Pictures/bluetooth_4.png" alt="Bluetooth" width="700" />

4. **Connected**: Once the pairing process is completed, your device will be connected to the Bluetooth device.

### Known issues:

- The taskbar may not display the correct screen width on some systems. Workaround: Open terminal on LXDE, and run the command `lxpanelctl menu`, then change the Width to 0%.
- Sparrow-Hawk (R-Car V4H): the camera cannot be selected in VLC with **Open Capture Device**. The picture goes through the ISP and is configured by libcamera. The only `/dev/video*` node that carries it (VIN, raw Bayer `RG10`) cannot be shown by VLC, reading it directly fails with `VIDIOC_STREAMON returned -1 (Broken pipe)`, and the other video nodes deliver nothing.
