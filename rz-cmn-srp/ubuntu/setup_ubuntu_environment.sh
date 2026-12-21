#!/bin/bash
# --------------------------------------------------------------------------------#
# Description:
# The main function orchestrates the entire process by calling a series of
# functions in sequence to prepare the Ubuntu base, configure the system,
# set up root and user passwords, and finally package the system into a WIC image.
# --------------------------------------------------------------------------------#

# Get the absolute path to the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PARENT_DIR=`realpath ..`

# Load config and environment scripts
. ${SCRIPT_DIR}/config.ini

source_env(){
	if [ "$UBUNTU_TYPE" = "CORE" ]; then
		. ${SCRIPT_DIR}/include/ubuntu_core/prepare_env.sh
		. ${SCRIPT_DIR}/include/ubuntu_core/prepare_rootfs.sh
		. ${SCRIPT_DIR}/include/ubuntu_core/prepare_conf.sh
	elif [ "$UBUNTU_TYPE" = "LXDE" ]; then
		. ${SCRIPT_DIR}/include/ubuntu_lxde/prepare_rootfs_qt.sh
		. ${SCRIPT_DIR}/include/ubuntu_lxde/prepare_conf.sh
		. ${SCRIPT_DIR}/include/ubuntu_lxde/create_swap.sh
	elif [ "$UBUNTU_TYPE" = "GNOME" ]; then
		. ${SCRIPT_DIR}/include/ubuntu_gnome/prepare_env.sh
		. ${SCRIPT_DIR}/include/ubuntu_gnome/prepare_rootfs.sh
		. ${SCRIPT_DIR}/include/ubuntu_gnome/prepare_conf.sh
	else
		echo "Invalid value passed for UBUNTU_TYPE . Set UBUNTU_TYPE to proper value (CORE / LXDE / GNOME) in config.ini file."
		exit 1
	fi
}
. ${SCRIPT_DIR}/include/common/create_wic.sh
. ${SCRIPT_DIR}/include/common/mount.sh
. ${SCRIPT_DIR}/include/common/install_gstreamer.sh
. ${SCRIPT_DIR}/include/common/install_renesas_library.sh
. ${SCRIPT_DIR}/include/common/install_weston.sh
. ${SCRIPT_DIR}/include/common/install_imdt_utils.sh
. ${SCRIPT_DIR}/include/common/yocto_working.sh
. ${SCRIPT_DIR}/include/common/prepare_ubuntu_base.sh
. ${SCRIPT_DIR}/include/common/allow_empty_password.sh
. ${SCRIPT_DIR}/include/common/prepare_env_rootfs.sh

# Load V4H support scripts (Sparrow Hawk (R-Car V4H SBC) board)
. ${SCRIPT_DIR}/include/common/install_v4h_pcie_firmware.sh
. ${SCRIPT_DIR}/include/common/install_powervr_graphics.sh
. ${SCRIPT_DIR}/include/common/install_pvr_userspace.sh
. ${SCRIPT_DIR}/include/common/setup_libdrm_pvr.sh
. ${SCRIPT_DIR}/include/common/setup_wayland_pvr.sh
. ${SCRIPT_DIR}/include/common/install_libcamera.sh
. ${SCRIPT_DIR}/include/common/install_libpisp.sh
. ${SCRIPT_DIR}/include/common/install_qos_userspace.sh
. ${SCRIPT_DIR}/script/common/install_graphics_v4h.sh

#---------------------------Log helper functions--------------------------------
log_warning(){
	string=$1
	echo -e "\033[33;1;4m${string}\033[0m"
}

log_error(){
	string=$1
	echo -e "\033[31;1;4m${string}\033[0m"
}

log_info(){
	string=$1
	echo -e "\033[32;1;4m${string}\033[0m"
}

# Returns 0 when the Yocto rootfs ($1) was built for an R-Car V4H board.
# V4H_BUILD in config.ini can force the answer: 1 = V4H, 0 = not V4H, auto = detect
# from the V4H device trees (r8a779g*, sparrow-hawk) staged under boot/.
is_v4h_build() {
	local yocto_rootfs="$1"
	case "${V4H_BUILD:-auto}" in
		1) return 0 ;;
		0) return 1 ;;
	esac
	find "${yocto_rootfs}/boot" \( -name 'r8a779g*.dtb' -o -name '*sparrow-hawk*.dtb' \) \
		-print -quit 2>/dev/null | grep -q .
}

# Handle the result of a V4H-only step: <return code> <step name> <yocto rootfs>
# A failure is fatal for a V4H build (the image would silently miss the GPU,
# camera or firmware support) and only a warning for any other board.
v4h_step_result() {
	local rc="$1" step="$2" yocto_rootfs="$3"
	[ "$rc" -eq 0 ] && return 0
	if is_v4h_build "$yocto_rootfs"; then
		log_error "${step} failed. It is required for V4H."
		exit 1
	fi
	log_warning "${step} failed or skipped (not a V4H build)."
	return 0
}

# Function to clean old build artifacts
cleanup_ubuntu_artifacts() {
	log_info "Cleaning up old Ubuntu rootfs artifacts..."
	rm -rf rootfs
}

# Main function for ubuntu core
main_ubuntu_core(){
	# Prepare the environment by checking for required files and directories
	prepare_env
	if [ $? -eq 1 ]; then
		echo "prepare_env failed."
		exit 1
	fi

	# Prepare the Ubuntu base system (install necessary binaries and setup rootfs)
	ubuntu_base_prepare
	if [ $? -eq 1 ]; then
		echo "ubuntu_base_prepare failed."
		exit 1
	fi

	# Prepare rootfs by copying relevant binaries and folders to the Ubuntu OS
	prepare_rootfs
	if [ $? -eq 1 ]; then
		echo "prepare_rootfs failed."
		exit 1
	fi

	# Set configuration files
	set_config
	if [ $? -eq 1 ]; then
		echo "set_config failed."
		exit 1
	fi

	# Prepare env file for rootfs
	prepare_env_rootfs "${SCRIPT_DIR}/config.ini"

	# Run script to fix dpkg install lock if any
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "dpkg-install-lock-fix.sh"

	# Run the script 'apt_install_base.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_CORE_SCRIPT_PATH} "apt_install_base.sh"
	if [ $? -eq 1 ]; then
		echo "set_config failed."
		exit 1
	fi

	# Mount chroot to install common packages
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "apt_common_install.sh"
	if [ $? -eq 1 ]; then
		echo "apt_common_install failed."
		exit 1
	fi

	# Run the script 'set_root_password.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_CORE_SCRIPT_PATH} "set_root_password.sh"
	if [ $? -eq 1 ]; then
		echo "set_root_password failed."
		exit 1
	fi

	# Run the script 'link_to_leagcy_iptables.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_CORE_SCRIPT_PATH} "link_to_leagcy_iptables.sh"
	if [ $? -eq 1 ]; then
		echo "link_to_leagcy_iptables failed."
		exit 1
	fi

	# Set up configuration after install packages
	set_config_after_install
	if [ $? -eq 1 ]; then
		echo "set_config_after_install failed."
		exit 1
	fi

	# Allow user ssh without password
	allow_empty_password_ssh
	if [ $? -eq 1 ]; then
		echo "allow_empty_password_ssh failed."
		exit 1
	fi

	# Install gstreamer to ubuntu
	install_gstreamer "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_gstreamer failed."
		exit 1
	fi

	# Install drpai and mmngr libraries
	install_renesas_library "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_renesas_library failed."
		exit 1
	fi

	# Install IMDT utils to ubuntu rootfs
	install_imdt_utils "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_imdt_utils failed."
		exit 1
	fi

	# Install weston to ubuntu
	install_weston "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_weston failed."
		exit 1
	fi

	log_info "Installing Sparrow Hawk (R-Car V4H SBC) board support..."
	install_v4h_pcie_firmware "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_v4h_pcie_firmware" "artifacts_rootfs_source"

	install_powervr_graphics "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_powervr_graphics" "artifacts_rootfs_source"

	install_pvr_userspace "artifacts_rootfs_source" "rootfs" "${SCRIPT_DIR}/files_to_add/pvr"
	v4h_step_result $? "install_pvr_userspace" "artifacts_rootfs_source"

	setup_libdrm_pvr "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "setup_libdrm_pvr" "artifacts_rootfs_source"

	setup_wayland_pvr "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "setup_wayland_pvr" "artifacts_rootfs_source"

	install_libcamera "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_libcamera" "artifacts_rootfs_source"

	install_libpisp "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_libpisp" "artifacts_rootfs_source"

	install_qos_userspace "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_qos_userspace" "artifacts_rootfs_source"

	# Install opencva
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "install-opencva.sh"
	if [ $? -eq 1 ]; then
		echo "install-opencva failed."
		exit 1
	fi

	# Setup dns and time
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "setup_dns_and_time.sh"
	if [ $? -eq 1 ]; then
		echo "setup dns and time failed."
		exit 1
	fi

	# Copy modprobe configs after all package installations are complete (no dpkg conflicts)
	copy_modprobe_conf "artifacts_rootfs_source" "rootfs"
	if [ $? -eq 1 ]; then
		echo "Warning: copy_modprobe_conf failed."
	fi

	# Package the root filesystem into a compressed archive (tarball)
	package_rootfs
	if [ $? -eq 1 ]; then
		echo "package_rootfs failed."
		exit 1
	fi

	# Create a WIC image from the rootfs
	create_wic
	if [ $? -eq 1 ]; then
		echo "create_wic failed."
		exit 1
	fi

	# Move WIC output to output yocto folder
	move_ubuntu_to_yocto_output
	if [ $? -eq 1 ]; then
		echo "move_ubuntu_to_yocto_output failed."
		exit 1
	fi
}

# Main function for ubuntu gnome
main_ubuntu_gnome(){
	# Prepare the environment by checking for required files and directories
	prepare_env
	if [ $? -eq 1 ]; then
		echo "prepare_env failed."
		exit 1
	fi

	# Prepare the Ubuntu base system (install necessary binaries and setup rootfs)
	ubuntu_base_prepare
	if [ $? -eq 1 ]; then
		echo "ubuntu_base_prepare failed."
		exit 1
	fi

	# Prepare rootfs by copying relevant binaries and folders to the Ubuntu OS
	prepare_rootfs
	if [ $? -eq 1 ]; then
		echo "prepare_rootfs failed."
		exit 1
	fi

	# Set configuration files
	set_config
	if [ $? -eq 1 ]; then
		echo "set_config failed."
		exit 1
	fi

	# Prepare env file for rootfs
	prepare_env_rootfs "${SCRIPT_DIR}/config.ini"

	# Run script to fix dpkg install lock if any
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "dpkg-install-lock-fix.sh"

	# Run the script 'apt_install_base.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_GNOME_SCRIPT_PATH} "apt_install_base.sh"
	if [ $? -eq 1 ]; then
		echo "apt_install_base failed."
		exit 1
	fi

	# Mount chroot to install common packages
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "apt_common_install.sh"
	if [ $? -eq 1 ]; then
		echo "apt_common_install failed."
		exit 1
	fi

	# Run the script 'set_root_password.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_GNOME_SCRIPT_PATH} "set_root_password.sh"
	if [ $? -eq 1 ]; then
		echo "set_root_password failed."
		exit 1
	fi

	# Run the script 'link_to_leagcy_iptables.sh' inside chroot environment
	chroot_run_1_script ${UBUNTU_GNOME_SCRIPT_PATH} "link_to_leagcy_iptables.sh"
	if [ $? -eq 1 ]; then
		echo "link_to_leagcy_iptables failed."
		exit 1
	fi

	# Set up configuration after install packages
	set_config_after_install
	if [ $? -eq 1 ]; then
		echo "set_config_after_install failed."
		exit 1
	fi

	# Allow user ssh without password
	allow_empty_password_ssh
	if [ $? -eq 1 ]; then
		echo "allow_empty_password_ssh failed."
		exit 1
	fi

	# Install gstreamer to ubuntu
	install_gstreamer "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_gstreamer failed."
		exit 1
	fi

	# Install drpai and mmngr libraries
	install_renesas_library "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_renesas_library failed."
		exit 1
	fi

	# Install IMDT utils to ubuntu rootfs
	install_imdt_utils "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_imdt_utils failed."
		exit 1
	fi

	# Install weston to ubuntu
	install_weston "rootfs" "artifacts_rootfs_source"
	if [ $? -eq 1 ]; then
		echo "install_weston failed."
		exit 1
	fi

	log_info "Installing Sparrow Hawk (R-Car V4H SBC) board support..."
	install_v4h_pcie_firmware "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_v4h_pcie_firmware" "artifacts_rootfs_source"

	install_powervr_graphics "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_powervr_graphics" "artifacts_rootfs_source"

	setup_libdrm_pvr "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "setup_libdrm_pvr" "artifacts_rootfs_source"

	setup_wayland_pvr "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "setup_wayland_pvr" "artifacts_rootfs_source"

	install_libcamera "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_libcamera" "artifacts_rootfs_source"

	install_libpisp "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_libpisp" "artifacts_rootfs_source"

	install_qos_userspace "artifacts_rootfs_source" "rootfs"
	v4h_step_result $? "install_qos_userspace" "artifacts_rootfs_source"

	log_info "Installing GNOME desktop with PowerVR acceleration..."
	# GPU-aware wrappers: needed on every board (pass-through without PowerVR)
	stage_gnome_assets "rootfs" "${SCRIPT_DIR}/files_to_add/pvr-gnome"
	if [ $? -eq 1 ]; then
		echo "stage_gnome_assets failed."
		exit 1
	fi

	# PowerVR userspace: required on V4H only
	install_pvr_userspace "artifacts_rootfs_source" "rootfs" "${SCRIPT_DIR}/files_to_add/pvr"
	v4h_step_result $? "install_pvr_userspace" "artifacts_rootfs_source"

	chroot_run_1_script ${UBUNTU_GNOME_SCRIPT_PATH} "setup_gnome_pvr_chroot.sh"
	if [ $? -eq 1 ]; then
		echo "setup_gnome_pvr_chroot failed."
		exit 1
	fi

	# The GNOME session is unusable without these, do not ship the image without them
	for required in usr/bin/gnome-shell.real usr/bin/Xwayland.real usr/sbin/gdm3; do
		if [ ! -e "rootfs/${required}" ]; then
			log_error "GNOME install check failed: rootfs/${required} is missing."
			exit 1
		fi
	done

	# Optional GDM automatic login (GNOME_AUTOLOGIN in config.ini)
	set_gdm_autologin
	if [ $? -eq 1 ]; then
		echo "set_gdm_autologin failed."
		exit 1
	fi

	# Install opencva
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "install-opencva.sh"
	if [ $? -eq 1 ]; then
		echo "install-opencva failed."
		exit 1
	fi

	# Setup dns and time
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "setup_dns_and_time.sh"
	if [ $? -eq 1 ]; then
		echo "setup dns and time failed."
		exit 1
	fi

	# Copy modprobe configs after all package installations are complete (no dpkg conflicts)
	copy_modprobe_conf "artifacts_rootfs_source" "rootfs"
	if [ $? -eq 1 ]; then
		echo "Warning: copy_modprobe_conf failed."
	fi

	# Package the root filesystem into a compressed archive (tarball)
	package_rootfs
	if [ $? -eq 1 ]; then
		echo "package_rootfs failed."
		exit 1
	fi

	# Create a WIC image from the rootfs
	create_wic
	if [ $? -eq 1 ]; then
		echo "create_wic failed."
		exit 1
	fi

	# Move WIC output to output yocto folder
	move_ubuntu_to_yocto_output
	if [ $? -eq 1 ]; then
		echo "move_ubuntu_to_yocto_output failed."
		exit 1
	fi
}

#######################################
# Function main use to run all script to build ubuntu os with lxde-desktop.
# It will be config ubuntu OS, install applications define in script.
# It package rootfs to tar file after run all script.
#
# Globals:
#   ROOTFS
# Arguments:
#   None
#######################################
main_ubuntu_lxde(){
	# Prepare the environment by checking for required files and directories
	prepare_env
	if [ $? -eq 1 ]; then
		echo "prepare_env failed."
		exit 1
	fi

	# Install qemu-user-static
	install_qemu
	if [ $? -eq 1 ]; then
		echo "install_qemu failed."
		exit 1
	fi
	echo "install_qemu completed successfully."

	# Prepare ubuntu base
	ubuntu_base_prepare
	if [ $? -eq 1 ]; then
		echo "ubuntu_base_prepare failed."
		exit 1
	fi

	# Prepare rootfs qt
	rootfs_qt
	if [ $? -eq 1 ]; then
		echo "rootfs_qt failed."
		exit 1
	fi

	# Set config
	set_config
	if [ $? -eq 1 ]; then
		echo "set_config failed."
		exit 1
	fi

	# Prepare env file for rootfs
	prepare_env_rootfs "${SCRIPT_DIR}/config.ini"

	# Run script to fix dpkg install lock if any
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "dpkg-install-lock-fix.sh"

	# Mount chroot to install basic package
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "apt_install_base.sh"
	if [ $? -eq 1 ]; then
		echo "apt_install_base failed."
		exit 1
	fi

	# Mount chroot to install common packages
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "apt_common_install.sh"
	if [ $? -eq 1 ]; then
		echo "apt_common_install failed."
		exit 1
	fi

	# Create user - normal user
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "create_user.sh"
	if [ $? -eq 1 ]; then
		echo "create_user failed."
		exit 1
	fi

	# Set root password
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "set_root_password.sh"
	if [ $? -eq 1 ]; then
		echo "set_root_password failed."
		exit 1
	fi

	# Allow user ssh without password
	allow_empty_password_ssh
	if [ $? -eq 1 ]; then
		echo "allow_empty_password_ssh failed."
		exit 1
	fi

	# Install drpai and mmngr libraries
	install_renesas_library "rootfs" "rootfs_qt"
	if [ $? -eq 1 ]; then
		echo "install_renesas_library failed."
		exit 1
	fi

	# Install IMDT utils to ubuntu rootfs
	install_imdt_utils "rootfs" "rootfs_qt"
	if [ $? -eq 1 ]; then
			echo "install_imdt_utils failed."
			exit 1
	fi

	log_info "Installing Sparrow Hawk (R-Car V4H SBC) board support for LXDE..."
	install_v4h_pcie_firmware "rootfs_qt" "rootfs"
	v4h_step_result $? "install_v4h_pcie_firmware" "rootfs_qt"

	install_powervr_graphics "rootfs_qt" "rootfs"
	v4h_step_result $? "install_powervr_graphics" "rootfs_qt"

	install_pvr_userspace "rootfs_qt" "rootfs" "${SCRIPT_DIR}/files_to_add/pvr"
	v4h_step_result $? "install_pvr_userspace" "rootfs_qt"

	setup_libdrm_pvr "rootfs_qt" "rootfs"
	v4h_step_result $? "setup_libdrm_pvr" "rootfs_qt"

	setup_wayland_pvr "rootfs_qt" "rootfs"
	v4h_step_result $? "setup_wayland_pvr" "rootfs_qt"

	install_libcamera "rootfs_qt" "rootfs"
	v4h_step_result $? "install_libcamera" "rootfs_qt"

	# libcamera GStreamer plugin and cam tool (LXDE only; the GStreamer core
	# and the other plugins come from the Ubuntu packages)
	install_libcamera_userspace "rootfs_qt" "rootfs"
	v4h_step_result $? "install_libcamera_userspace" "rootfs_qt"

	install_libpisp "rootfs_qt" "rootfs"
	v4h_step_result $? "install_libpisp" "rootfs_qt"

	install_qos_userspace "rootfs_qt" "rootfs"
	v4h_step_result $? "install_qos_userspace" "rootfs_qt"

	# Install wifi and bluetooth packages
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "apt_wifi_ble.sh"
	if [ $? -eq 1 ]; then
		echo "apt_wifi_ble failed."
		exit 1
	fi

	# Install lxde desktop
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "apt_lxde_desktop.sh"
	if [ $? -eq 1 ]; then
		echo "apt_lxde_desktop failed."
		exit 1
	fi

	# Install blueman for bluetooth (on 20.04 and above)
	# Get the ubuntu version
	version=$(echo "$UBUNTU_LATEST_IMAGE" | grep -oP '\d+\.\d+')
	major_version=$(echo "$version" | cut -d '.' -f 1)

	if [ "$major_version" -ge 20 ]; then
		chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "apt_blueman.sh"
	fi
	if [ $? -eq 1 ]; then
		echo "apt_blueman failed."
		exit 1
	fi

	# Install audio and video packages
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "apt_audio_video.sh"
	if [ $? -eq 1 ]; then
		echo "apt_audio_video failed."
		exit 1
	fi

	# Check that cam and the libcamera GStreamer plugin have all their libraries
	verify_libcamera_userspace "rootfs"
	if [ $? -eq 1 ]; then
		log_warning "verify_libcamera_userspace reported missing items."
	fi

	# Install opencva
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "install-opencva.sh"
	if [ $? -eq 1 ]; then
		echo "install-opencva failed."
		exit 1
	fi
	
	# Setup DNS and time
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "setup_dns_and_time.sh"
	if [ $? -eq 1 ]; then
		echo "setup dns and time failed."
		exit 1
	fi

	# Set up configuration after install packages
	set_config_after_install
	if [ $? -eq 1 ]; then
		echo "set_config_after_install failed."
		exit 1
	fi

	# Execute some commands right after modifying config
	chroot_run_1_script ${UBUNTU_LXDE_SCRIPT_PATH} "enable_service.sh"
	if [ $? -eq 1 ]; then
		echo "enable_service failed."
		exit 1
	fi

	# Enable ping for non-root users
	chroot_run_1_script ${UBUNTU_COMMON_SCRIPT_PATH} "enable_ping.sh"
	if [ $? -eq 1 ]; then
		echo "enable_service failed."
		exit 1
	fi

	# Package rootfs to tar file
	package_rootfs
	if [ $? -eq 1 ]; then
		echo "package_rootfs failed."
		exit 1
	fi

	# Create a WIC image from the rootfs
	create_wic
	if [ $? -eq 1 ]; then
		echo "create_wic failed."
		exit 1
	fi

	# Move WIC output to output yocto folder
	move_ubuntu_to_yocto_output
	if [ $? -eq 1 ]; then
		echo "move_ubuntu_to_yocto_output failed."
		exit 1
	fi
}

# Ensure the Yocto artifacts exist at the specified path
# Usage: check_yocto_artifacts <yocto_artifacts_dir>
check_yocto_artifacts() {
	local artifacts_dir="$1"
	local artifacts_path="${artifacts_dir}/${renesas_ubuntu_input_name}"

	# Check if artifacts dir is exist
	if [ ! -d "${artifacts_dir}" ]; then
		log_error "Yocto build directory not found: ${artifacts_dir}"
		log_error "Please ensure the Yocto build directory exists."
		guideline
		exit 1
	fi

	# Check if artifacts path is exist
	if [ ! -f "${artifacts_path}" ]; then
		log_error "Yocto artifact not found: ${artifacts_path}"
		log_error "Please ensure the build completed and the file exists."
		guideline
		exit 1
	fi

	log_info "Found Yocto artifact: ${artifacts_path}"
	cp "${artifacts_path}" "${renesas_ubuntu_input_name}"
}

# Run ubuntu build based on the first argument
run_ubuntu_build() {
	local ubuntu_type=$1

	case "$ubuntu_type" in
		ubuntu-core)
			UBUNTU_TYPE="CORE"
			OUTPUT_ROOTFS="ubuntu-core-image"
			OUTPUT_WIC="ubuntu-core-image.wic"
			cleanup_ubuntu_artifacts

			source_env
			main_ubuntu_core
			;;
		ubuntu-lxde)
			UBUNTU_TYPE="LXDE"
			OUTPUT_ROOTFS="ubuntu-lxde-image"
			OUTPUT_WIC="ubuntu-lxde-image.wic"
			cleanup_ubuntu_artifacts

			source_env
			main_ubuntu_lxde
			;;
		ubuntu-gnome)
			UBUNTU_TYPE="GNOME"
			OUTPUT_ROOTFS="ubuntu-gnome-image"
			OUTPUT_WIC="ubuntu-gnome-image.wic"
			cleanup_ubuntu_artifacts

			source_env
			main_ubuntu_gnome
			;;
		all-ubuntu-images)
			UBUNTU_TYPE="CORE"
			OUTPUT_ROOTFS="ubuntu-core-image"
			OUTPUT_WIC="ubuntu-core-image.wic"
			cleanup_ubuntu_artifacts

			source_env
			main_ubuntu_core

			# Clean old build artifacts before next build
			cleanup_ubuntu_artifacts

			UBUNTU_TYPE="LXDE"
			OUTPUT_ROOTFS="ubuntu-lxde-image"
			OUTPUT_WIC="ubuntu-lxde-image.wic"
			source_env
			main_ubuntu_lxde

			# Clean old build artifacts before next build
			cleanup_ubuntu_artifacts

			UBUNTU_TYPE="GNOME"
			OUTPUT_ROOTFS="ubuntu-gnome-image"
			OUTPUT_WIC="ubuntu-gnome-image.wic"
			source_env
			main_ubuntu_gnome
			;;
		*)
			echo "Unknown UBUNTU_TYPE: $ubuntu_type. Please set it to CORE, LXDE, GNOME, or ALL."
			return 1
			;;
	esac
}
