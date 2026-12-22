#!/bin/bash
# --------------------------------------------------------------------------#
# Description:
# PowerVR userspace layout shared by the Core, LXDE and GNOME images (V4H only).
#  - stage_gnome_assets: GNOME only. The GPU-aware wrappers, the shim libraries
#    and the session environment (files_to_add/pvr-gnome). Its wrappers fall
#    back to the stock Mesa behaviour when there is no PowerVR.
#  - install_pvr_userspace: the PowerVR userspace (V4H only): 16 PowerVR libraries
#    and the pkg-config and OpenCL ICD files from the Yocto rootfs,
#    libpvrWAYLAND_WSEGL.so.3.1.1 and the small files of files_to_add/pvr
#    (udev rule, pvr-run), the SONAME symlinks, the module autoload and the
#    Vulkan ICD link.
# The chroot half is done by script/ubuntu_gnome/setup_gnome_pvr_chroot.sh.
# --------------------------------------------------------------------------#

# Convert a path to an absolute one (relative paths are resolved from $PWD).
_gnome_abs_path() {
	local dir="$1"
	if [[ "$dir" != /* ]]; then
		dir="$(cd "$dir" 2>/dev/null && pwd)" || dir="${PWD}/${1}"
	fi
	echo "$dir"
}

# safe_link <rootfs> <dir> <target> <name>
# Create <dir>/<name> -> <target> only when the target exists in the rootfs, so
# the rootfs never gets a dangling link. Absolute targets are resolved against
# <rootfs>, relative targets against <dir>. Create the versioned file's links
# before the links that point at them.
safe_link() {
	local rootfs="$1" dir="$2" target="$3" name="$4" resolved
	case "$target" in
		/*) resolved="${rootfs}${target}" ;;
		*)  resolved="${dir}/${target}" ;;
	esac
	if [ ! -e "$resolved" ]; then
		echo "ERROR: cannot link ${name} -> ${target}: ${resolved} does not exist"
		return 1
	fi
	ln -sfn "$target" "${dir}/${name}"
}

# stage_gnome_assets <ubuntu_rootfs> [assets_dir]
stage_gnome_assets() {
	local ubuntu_rootfs
	ubuntu_rootfs="$(_gnome_abs_path "${1:-.}")"
	local assets_dir
	assets_dir="$(_gnome_abs_path "${2:-${SCRIPT_DIR}/files_to_add/pvr-gnome}")"

	if [ ! -d "$ubuntu_rootfs" ]; then
		echo "ERROR: Ubuntu rootfs directory does not exist: $ubuntu_rootfs"
		return 1
	fi
	if [ ! -d "$assets_dir" ] || [ -z "$(ls -A "$assets_dir" 2>/dev/null)" ]; then
		echo "ERROR: pvr-gnome assets directory not found or empty: $assets_dir"
		return 1
	fi

	echo "Staging pvr-gnome assets from: $assets_dir"
	cp -a --no-preserve=ownership "${assets_dir}"/. "${ubuntu_rootfs}/" || return 1
	if [ ! -f "${ubuntu_rootfs}/usr/share/pvr-gnome/gnome-shell-wrapper" ]; then
		echo "ERROR: gnome-shell-wrapper not found after staging -- asset copy failed"
		return 1
	fi
	echo "OK: Staged pvr-gnome asset tree into Ubuntu rootfs"
	return 0
}

# install_pvr_userspace <yocto_rootfs> <ubuntu_rootfs> [pvr_dir]
install_pvr_userspace() {
	local yocto_rootfs ubuntu_rootfs pvr_dir
	yocto_rootfs="$(_gnome_abs_path "${1:-.}")"
	ubuntu_rootfs="$(_gnome_abs_path "${2:-.}")"
	pvr_dir="$(_gnome_abs_path "${3:-${SCRIPT_DIR}/files_to_add/pvr}")"

	# Validate inputs
	if [ ! -d "$ubuntu_rootfs" ]; then
		echo "ERROR: Ubuntu rootfs directory does not exist: $ubuntu_rootfs"
		return 1
	fi
	if [ ! -d "$pvr_dir" ] || [ -z "$(ls -A "$pvr_dir" 2>/dev/null)" ]; then
		echo "ERROR: Base PVR files directory not found or empty: $pvr_dir"
		return 1
	fi

	echo "Staging the PowerVR userspace into Ubuntu rootfs..."

	# ===== (a1) Copy Yocto-identical PVR .so files from Yocto rootfs =====
	echo ""
	echo "Copying Yocto-identical PVR .so files from: $yocto_rootfs/usr/lib/pvr/"
	local yocto_pvr="${yocto_rootfs}/usr/lib/pvr"
	local ubuntu_pvr="${ubuntu_rootfs}/usr/lib/aarch64-linux-gnu/pvr"
	if [ ! -d "$yocto_pvr" ]; then
		echo "ERROR: Yocto PVR directory not found: $yocto_pvr"
		return 1
	fi
	mkdir -p "$ubuntu_pvr"
	local yocto_libs=(
		libEGL.so libGLESv2.so libIMGegl.so libPVRScopeServices.so
		libdlc_REL.so libpvrDRM_WSEGL.so libsrv_um.so libsutu_display.so
		libufwriter.so libusc.so
	)
	local lib
	for lib in "${yocto_libs[@]}"; do
		if [ ! -f "${yocto_pvr}/${lib}" ]; then
			echo "ERROR: Missing Yocto PVR lib: ${yocto_pvr}/${lib}"
			return 1
		fi
		cp -a "${yocto_pvr}/${lib}" "${ubuntu_pvr}/${lib}" || return 1
	done
	echo "OK: ${#yocto_libs[@]} Yocto-identical .so files copied into Ubuntu rootfs"

	# dlcsrv_REL is byte-identical to the Yocto binary (/usr/local/bin there),
	# take it from the Yocto rootfs instead of keeping a copy in git.
	local dlcsrv=""
	for dlcsrv in "${yocto_rootfs}/usr/local/bin/dlcsrv_REL" "${yocto_rootfs}/usr/bin/dlcsrv_REL"; do
		[ -f "$dlcsrv" ] && break
		dlcsrv=""
	done
	if [ -z "$dlcsrv" ]; then
		echo "ERROR: Missing Yocto dlcsrv_REL (looked in usr/local/bin and usr/bin)"
		return 1
	fi
	install -D -m 0755 "$dlcsrv" "${ubuntu_rootfs}/usr/bin/dlcsrv_REL" || return 1
	echo "OK: dlcsrv_REL copied from the Yocto rootfs"

	# ===== (a2) Copy the OpenCL, Vulkan, GBM and Wayland PVR libraries from Yocto =====
	# The Yocto recipes build these six libraries, so no copy is kept in git:
	#  - libPVROCL.so, libVK_IMG.so: rcar-gfx binaries (gles-user-module)
	#  - libgbm.so, libgbm_kms.so: pvr-libgbm (MIT)
	#  - libwayland-kms.so: pvr-wayland-kms (MIT)
	#  - libkms.so: libdrm with the Add-libkms patch (MIT)
	# Note: libpvrWAYLAND_WSEGL.so.3.1.1 (MIT) is NOT taken from Yocto because the
	# Yocto build (ef1e31db) lacks zwp_linux_dmabuf_feedback_v1 and fails
	# eglInitialize() with 0x3001 on GNOME/Mutter; it is staged from files_to_add/pvr.
	echo ""
	echo "Copying the OpenCL, Vulkan, GBM and Wayland-KMS PVR libraries from: $yocto_rootfs"
	local yocto_files=(
		usr/lib/pvr/libPVROCL.so
		usr/lib/pvr/libVK_IMG.so
		usr/lib/pvr/libgbm.so.1.0.0
		usr/lib/pvr/libwayland-kms.so.0.0.0
		usr/lib/libkms.so.1.0.0
	)
	local yfile
	for yfile in "${yocto_files[@]}"; do
		if [ ! -f "${yocto_rootfs}/${yfile}" ]; then
			echo "ERROR: Missing Yocto file: ${yocto_rootfs}/${yfile}"
			return 1
		fi
		cp -a "${yocto_rootfs}/${yfile}" "${ubuntu_pvr}/$(basename "$yfile")" || return 1
	done
	# The GBM backend goes to /usr/lib/gbm, not to the pvr directory
	if [ ! -f "${yocto_pvr}/gbm/libgbm_kms.so.1.0.0" ]; then
		echo "ERROR: Missing Yocto file: ${yocto_pvr}/gbm/libgbm_kms.so.1.0.0"
		return 1
	fi
	mkdir -p "${ubuntu_rootfs}/usr/lib/gbm" || return 1
	cp -a "${yocto_pvr}/gbm/libgbm_kms.so.1.0.0" "${ubuntu_rootfs}/usr/lib/gbm/" || return 1
	echo "OK: $((${#yocto_files[@]} + 1)) PVR libraries copied from the Yocto rootfs"

	# egl.pc and glesv2.pc: the Yocto files have libdir=/usr/lib; the PowerVR
	# libraries are in /usr/lib/aarch64-linux-gnu/pvr in the Ubuntu image.
	echo ""
	echo "Creating the PVR pkg-config files and the OpenCL ICD from the Yocto files..."
	local pc
	mkdir -p "${ubuntu_pvr}/pkgconfig" || return 1
	for pc in egl.pc glesv2.pc; do
		if [ ! -f "${yocto_pvr}/pkgconfig/${pc}" ]; then
			echo "ERROR: Missing Yocto file: ${yocto_pvr}/pkgconfig/${pc}"
			return 1
		fi
		sed 's#^libdir=.*#libdir=/usr/lib/aarch64-linux-gnu/pvr#' \
			"${yocto_pvr}/pkgconfig/${pc}" > "${ubuntu_pvr}/pkgconfig/${pc}" || return 1
		if ! grep -q '^libdir=/usr/lib/aarch64-linux-gnu/pvr$' "${ubuntu_pvr}/pkgconfig/${pc}"; then
			echo "ERROR: ${pc} from Yocto has no libdir line to rewrite"
			return 1
		fi
		chmod 644 "${ubuntu_pvr}/pkgconfig/${pc}"
	done

	# IMG.icd: the Yocto file names /usr/lib/pvr/libPVROCL.so
	local yocto_icd="${yocto_rootfs}/usr/share/pvr/OpenCL/vendors/IMG.icd"
	if [ ! -f "$yocto_icd" ]; then
		echo "ERROR: Missing Yocto file: $yocto_icd"
		return 1
	fi
	mkdir -p "${ubuntu_rootfs}/etc/OpenCL/vendors" || return 1
	sed 's#/usr/lib/pvr/#/usr/lib/aarch64-linux-gnu/pvr/#' "$yocto_icd" \
		> "${ubuntu_rootfs}/etc/OpenCL/vendors/IMG.icd" || return 1
	if ! grep -q '^/usr/lib/aarch64-linux-gnu/pvr/libPVROCL.so$' "${ubuntu_rootfs}/etc/OpenCL/vendors/IMG.icd"; then
		echo "ERROR: IMG.icd from Yocto does not name /usr/lib/pvr/libPVROCL.so"
		return 1
	fi
	chmod 644 "${ubuntu_rootfs}/etc/OpenCL/vendors/IMG.icd"
	echo "OK: egl.pc, glesv2.pc and IMG.icd created"

	# ===== (a3) Copy files_to_add/pvr (libpvrWAYLAND_WSEGL, udev rule, pvr-run) =====
	echo ""
	echo "Copying libpvrWAYLAND_WSEGL.so.3.1.1, udev rule and pvr-run from: $pvr_dir"
	cp -a --no-preserve=ownership "${pvr_dir}"/. "${ubuntu_rootfs}/" || return 1
	if [ ! -f "${ubuntu_pvr}/libpvrWAYLAND_WSEGL.so.3.1.1" ]; then
		echo "ERROR: Missing libpvrWAYLAND_WSEGL.so.3.1.1 after staging from $pvr_dir"
		return 1
	fi
	echo "OK: libpvrWAYLAND_WSEGL.so.3.1.1, udev rule and pvr-run copied into Ubuntu rootfs"

	# ===== (b) Create symlinks matching the deb layout =====
	# "<link name> <target>"; a link is listed after the file it points at.
	echo ""
	echo "Creating PVR symlinks in rootfs..."
	local pvr_links=(
		"libEGL.so.1 libEGL.so"
		"libGLESv2.so.2 libGLESv2.so"
		"libOpenCL.so libPVROCL.so"
		"libgbm.so.1 libgbm.so.1.0.0"
		"libgbm.so libgbm.so.1"
		"libkms.so.1 libkms.so.1.0.0"
		"libkms.so libkms.so.1"
		"libpvrWAYLAND_WSEGL.so.3 libpvrWAYLAND_WSEGL.so.3.1.1"
		"libpvrWAYLAND_WSEGL.so libpvrWAYLAND_WSEGL.so.3"
		"libwayland-kms.so.0 libwayland-kms.so.0.0.0"
	)
	local gbm_links=(
		"libgbm_kms.so.1 libgbm_kms.so.1.0.0"
		"libgbm_kms.so libgbm_kms.so.1"
	)
	local link name target
	for link in "${pvr_links[@]}"; do
		read -r name target <<< "$link"
		safe_link "$ubuntu_rootfs" "${ubuntu_rootfs}/usr/lib/aarch64-linux-gnu/pvr" "$target" "$name" || return 1
	done
	echo "OK: ${#pvr_links[@]} symlinks created in pvr/"
	for link in "${gbm_links[@]}"; do
		read -r name target <<< "$link"
		safe_link "$ubuntu_rootfs" "${ubuntu_rootfs}/usr/lib/gbm" "$target" "$name" || return 1
	done
	echo "OK: ${#gbm_links[@]} symlinks created in gbm/"

	# ===== (c) Autoload pvrsrvkm kernel module at boot =====
	echo ""
	echo "Setting up pvrsrvkm module autoload..."
	mkdir -p "${ubuntu_rootfs}/usr/lib/modules-load.d" || return 1
	echo "pvrsrvkm" > "${ubuntu_rootfs}/usr/lib/modules-load.d/pvrsrvkm.conf" || return 1
	echo "OK: Created /usr/lib/modules-load.d/pvrsrvkm.conf"

	# ===== (d) Vulkan ICD symlink =====
	# The ICD file itself is installed by install_powervr_graphics from the Yocto
	# rootfs (/usr/share/pvr/vulkan/icd.d/powervr_icd.json).
	echo ""
	echo "Creating Vulkan ICD symlink..."
	mkdir -p "${ubuntu_rootfs}/etc/vulkan/icd.d" || return 1
	safe_link "$ubuntu_rootfs" "${ubuntu_rootfs}/etc/vulkan/icd.d" \
		/usr/share/pvr/vulkan/icd.d/powervr_icd.json powervr_icd.json || return 1
	echo "OK: Created /etc/vulkan/icd.d/powervr_icd.json symlink"

	# ===== Summary =====
	echo ""
	echo "PowerVR userspace staging summary:"
	echo "  base PVR: $((${#yocto_libs[@]} + ${#yocto_files[@]} + 1)) .so + dlcsrv_REL + pkg-config and OpenCL ICD files from the Yocto rootfs, libpvrWAYLAND_WSEGL.so.3.1.1, udev rule and pvr-run from files_to_add/pvr"
	echo "  symlinks: $((${#pvr_links[@]} + ${#gbm_links[@]})) SONAME symlinks (${#pvr_links[@]} pvr/ + ${#gbm_links[@]} gbm/)"
	echo "  module:   pvrsrvkm.conf autoload"
	echo "  vulkan:   ICD symlink -> powervr_icd.json"
	echo "SUCCESS: PowerVR files staged to Ubuntu rootfs"
	return 0
}
