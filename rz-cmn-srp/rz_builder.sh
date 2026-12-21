#!/bin/bash

# Refresh sudo timestamp to prevent password prompts during script execution
sudo -v
while true; do
	sudo -n true
	sleep 60
	kill -0 "$$" || exit
done 2>/dev/null &

# Version: Default
# -----------------------------Yocto package------------------------------------
# Make sure that the following packages have been downloaded from the official website
# RZ/G Verified Linux Package [5.10-CIP] V3.0.5 update1
REN_LINUX_BSP_PKG="RTK0EF0045Z0021AZJ-v3.0.5-update1"
REN_LINUX_BSP_META="rzg_vlp_v3.0.5"

# RZ MPU Graphics Library Evaluation Version V1.1.2
REN_GPU_MALI_LIB_PKG="RTK0EF0045Z13001ZJ-v1.1.2_EN"
REN_GPU_MALI_LIB_META_FEATURE="meta-rz-features_graphics_v1.1.2"

# RZ MPU Codec Library Evaluation Version V1.1.0
REN_VEDIO_CODEC_LIB_PKG="RTK0EF0045Z15001ZJ-v1.1.0_EN"
REN_VEDIO_CODEC_LIB_META_FEATURE="meta-rz-features_codec_v1.1.0"

# RZ/V2H Hardware Codec: the codec layer (meta-rz-codecs: UVCS/OMX v4.3.4.0, DRP) is taken directly from the
# RZ/V2H AI SDK v8.00 source package and extracted as meta-rz-codecs-v2h, next to the RZ/G2L one
REN_V2H_SDK_PKG="RTK0EF0180F08000SJ_linux-src"
REN_V2H_SDK_RECIPE_TAR="rzv2h_ai-sdk_yocto_recipe_v8.00.tar.gz"
REN_V2H_SDK_CODEC_LAYER="meta-rz-features/meta-rz-codecs"
REN_V2H_CODEC_LAYER="meta-rz-features/meta-rz-codecs-v2h"

SUFFIX_ZIP=".zip"
SUFFIX_TAR=".tar.gz"

LSB_ID_OK="Ubuntu"
LSB_REL_OK="24.04"

TOP_DIR=$(pwd)

JQ="${TOP_DIR}/jq-linux-amd64"
PATCH_FILE="${TOP_DIR}/git_patch.json"
CONFIG_JSON="${TOP_DIR}/config.json"
LAYER_OVERRIDE_JSON="${TOP_DIR}/layer_override.json"

DEFAULT_MACHINE=$("${JQ}" -r '.defaults.machine' "$CONFIG_JSON")
DEFAULT_IMG=$("${JQ}" -r '.defaults.image' "$CONFIG_JSON")

# Default image is core-image-weston
IMAGE="${IMAGE:-${DEFAULT_IMG:-core-image-weston}}"

# Default machine is rz-cmn
MACHINE="${MACHINE:-${DEFAULT_MACHINE:-rz-cmn}}"

export IMAGE MACHINE

RZ_FEATURE_CODEC="True"
# ------------------------------------------------------------------------------

# -----------------------------Global variable------------------------------------
# ------------------------------------------------------------------------------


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
	echo -e "\033[32;1;24m${string}\033[0m"
}

log_info_header(){
	string=$1
	echo -e "\033[32;1;4m${string}\033[0m"
}

#--------------------------------xxxxx------------------------------------------
# Guidance
guideline() {
	# Check if the JSON file exists
	if [[ ! -f "$CONFIG_JSON" ]]; then
		echo "JSON file '$CONFIG_JSON' not found!"
		exit 1
	fi

	# Extract all values from the JSON file and number them
	VALUES=$("${JQ}" -r '.images | del(.static) | .. | select(type == "string" or type == "number")' "$CONFIG_JSON")

	# Initialize counter
	COUNTER=1

	echo "------------------------------------------------------------"
	echo "Syntax Error!!!"
	echo "How to use script:"
	echo "Syntax:"
	echo ""
	echo "========="
	echo "Build yocto/ubuntu"
	echo "$ MACHINE=<machine_name> IMAGE=<target_image> DISTRO=<target_distro> ./rz_builder.sh <target_build> <target_dir>"
	echo "--------------------------"
	echo " - <machine_name>: the target machine name (e.g., rzg2l-sbc, rz-cmn, etc.)."
	echo " - <target_image>: the target Yocto build image. It can be one from the following list of supported images"

	# Print numbered values
	while IFS= read -r VALUE; do
		echo "	$COUNTER. $VALUE"
		((COUNTER++))
	done <<< "$VALUES"

	VALUES=$("${JQ}" -r '.images.static[][0] | .. | select(type == "string" or type == "number")' "$CONFIG_JSON")
	while IFS= read -r VALUE; do
		echo "	$COUNTER. $VALUE"
		((COUNTER++))
	done <<< "$VALUES"
	echo "Note:"
	echo "	- If IMAGE is not set, the default image is '${DEFAULT_IMG}'."
	echo "	- If MACHINE is not set, the default is '${DEFAULT_MACHINE}'."
	echo "Special cases:"
	NUM_CASES=$("${JQ}" -r '.images.static | length' "$CONFIG_JSON")
	COUNTER=0
	while [ "$COUNTER" -lt "$NUM_CASES" ]; do
		VALUES=$("${JQ}" -r --argjson index "$COUNTER" '.images.static[$index][] | .. | select(type == "string" or type == "number")' "$CONFIG_JSON")
		IMG=$(echo "$VALUES" | head -n1)
		DESC=$(echo "$VALUES" | tail -n +2 | tr '\n' ' ')
		echo "	- If IMAGE is set to '${IMG}', ${DESC}."
		((COUNTER++))
	done
	echo "	NOTE: For all special cases, DISTRO value is subjective and may end up mixing packages from both the IMAGE & DISTRO parameter."
	echo "Parameters:"
	echo "-----------"
	echo "	- <target_build>: specific  build action. It can be an image build (1) or a SDK build (2) as follows"
	echo "		1. build"
	echo "		2. build-sdk"
	echo "	- <target_dir>: the build directory"
	echo " 		If <target_dir> is not set, current directory will be selected"
	echo "	- <target_distro>: The target Yocto distribution. Common options include:"
	echo "		1. poky"
	echo "		2. ubuntu-tiny"
	echo "Note:"
	echo "  - If DISTRO is not set, 'poky' will be selected by default."
	echo "  - If IMAGE is set to one of type 'ubuntu', DISTRO is automatically overiden to 'ubuntu-tiny'."
	echo ""
	echo "For example: "
	echo "$ MACHINE=rz-cmn IMAGE=renesas-core-image-cli ./rz_builder.sh build ~/yocto-build"
	echo "--------------------------------------------------------------------------------------------------"
}

clean_repository() {
	if [ -d ".git" ]; then
		echo "Cleaning the working directory..."
		git checkout .
		git clean -fdx

		echo "Fetching updates from remote..."
		git fetch --tags --prune
	fi
}

add_files() {
	local key=$1

	# Get the add_files data from JSON
	local add_files
	add_files=$("${JQ}" -r --arg key "$key" '.[$key].add_files' "$PATCH_FILE")

	if [ $? -ne 0 ]; then
		echo "Error: Failed to parse JSON file for files."
		exit 1
	fi

	# Check if add_files is empty or null
	if [ -z "$add_files" ] || [ "$add_files" == "null" ]; then
		echo "No files to add for $key (add_files is empty)"
		return 0
	fi

	# Check if any of the add_files entries have empty source and target fields
	invalid_entries=$(echo "$add_files" | grep -E '"source": ""| "target": ""')

	if [ -n "$invalid_entries" ]; then
		echo "No files to add for $key (invalid source/target entries found)"
		return 0
	fi

	echo "Files to add in $key: $add_files"

	# Loop through the add_files list
	while IFS= read -r file_info; do
		local source target
		source=""
		target=""

		# Extract the source and target from add_files lists
		source=${TOP_DIR}/$(echo "$file_info" | ${JQ} -r '.source')
		target=${RZ_TARGET_DIR}/$(echo "$file_info" | ${JQ} -r '.target')

		# Create target folder if it's missing
		if [ ! -d "$target" ]; then
			echo "Missing $target, creating directory..."
			mkdir -p "$target"
		fi

		echo "Processing: $source -> $target"

		# Check if the source file actually exists before copying
		if [ -f "$source" ]; then
			echo "Copying file from $source to $target"
			cp "$source" "$target"
		else
			echo "Source file does not exist: $source"
		fi
	done <<< "$("${JQ}" -c '.[]' <<< "$add_files")"
}

apply_patches() {
	local key="$1"

	echo "Applying patches for ${key}"

	# Get the list of patches from the JSON file
	local patch_list

	patch_list=$("${JQ}" -r --arg key "$key" '.[$key].patches[]?' "$PATCH_FILE")
	if [ $? -ne 0 ]; then
		echo "Error: Failed to parse JSON file."
		exit 1
	fi

	# Check if the patch list is empty or null
	if [ -z "${patch_list}" ]; then
		echo "No patches to apply for ${key}"
		return 0
	fi

	echo "Patch list: ${patch_list}"

	# Apply each patch
	echo "${patch_list}" | while IFS= read -r local_patch; do
	local_patch=$(echo "${local_patch}" | xargs)
	if [ -f "${TOP_DIR}/${local_patch}" ]; then
		echo "Applying local patch: ${TOP_DIR}/${local_patch}"
		if [ ! -d ".git" ]; then
			patch -p1 < "${TOP_DIR}/${local_patch}"
		else
			git apply --ignore-whitespace "${TOP_DIR}/${local_patch}"
		fi
		if [ $? -ne 0 ]; then
			echo "Error: Failed to apply patch ${TOP_DIR}/${local_patch}."
			exit 1
		fi
	fi
	done
}

check_and_set_dir() {
	if [ -n "$1" ]; then
		TARGET_DIR=$1
		if [ ! -d "$TARGET_DIR" ]; then
			echo "TARGET_DIR ($TARGET_DIR) not present. One will be created."
		fi
	else
		TARGET_DIR=$(pwd)
		echo "Current directory is $TARGET_DIR"
	fi
	WORKSPACE=$(pwd)
	export WORKSPACE
	RZ_TARGET_DIR="${TARGET_DIR}/yocto_rzcmn_board"
	export RZ_TARGET_DIR
}

check_pkg_require(){
	# check required pacakages are downloaded from Renesas website and local package
	check=0

	echo "Checking linux version: "
	lsb_id=$(lsb_release -i | cut -f2)
	lsb_rel=$(lsb_release -r | cut -f2)

	if [ "${lsb_id}" != "${LSB_ID_OK}" ] || [ "${lsb_rel}" != "${LSB_REL_OK}" ]; then
		echo "Only known working OS is ${LSB_REL_OK}. Kindly ensure this script is run on a supported OS or docker container"
		exit 0
	fi

	echo "Checking package dependencies..."
	#if [ ! -e ${REN_LINUX_BSP_PKG}${SUFFIX_ZIP} ];then
	#    log_error "Cannot find ${REN_LINUX_BSP_PKG}${SUFFIX_ZIP} !"
	#    echo "Please download 'RZ/G Verified Linux Package' from Renesas RZ/G2L Website (https://www.renesas.com/us/en/document/swo/rzg-verified-linux-package-v305-update1rtk0ef0045z0021azj-v305-update1zip?r=1597481)"
	#    check=1
	#fi
	# if [ ! -e ${REN_GPU_MALI_LIB_PKG}${SUFFIX_ZIP} ];then
	# 	log_error "Cannot find ${REN_GPU_MALI_LIB_PKG}${SUFFIX_ZIP} !"
	# 	echo "Please download 'RZ MPU Graphics Library' from Renesas RZ/G2L Website (https://www.renesas.com/us/en/document/swo/rz-mpu-graphics-library-evaluation-version-rzg2l-and-rzg2lc-rtk0ef0045z13001zj-v112enzip)"
	# 	check=2
	# fi
	if [ ! -e "${TOP_DIR}/${REN_VEDIO_CODEC_LIB_PKG}${SUFFIX_ZIP}" ]; then
		log_error "Cannot find ${REN_VEDIO_CODEC_LIB_PKG}${SUFFIX_ZIP} !"
		echo "Please download 'RZ MPU Codec Library' from Renesas RZ/G2L Website (https://www.renesas.com/us/en/document/swo/rz-mpu-video-codec-library-evaluation-version-rzg2l-rtk0ef0045z15001zj-v110xxzip?r=1535641)"
		check=3
	fi
	if [ ! -e "${TOP_DIR}/${REN_V2H_SDK_PKG}${SUFFIX_ZIP}" ]; then
		log_error "Cannot find ${REN_V2H_SDK_PKG}${SUFFIX_ZIP} !"
		echo "Please download 'RZ/V2H AI SDK v8.00 source code' (${REN_V2H_SDK_PKG}${SUFFIX_ZIP}) from Renesas RZ/V2H AI SDK Website (https://www.renesas.com/en/document/sws/rzv2h-ai-sdk-v800-source-code)"
		check=4
	fi

	[ ${check} -ne 0 ] && echo "Package check failed. Fix errors and copy dependencies here." && exit 1
}

check_patch_require() {
	echo "Checking patch dependencies..."

	# Extract repository names from the JSON file
	repositories=$("${JQ}" -r 'keys[]' "${PATCH_FILE}")

	# Loop through each repository
	for repository_name in $repositories; do
		echo "Checking patches for repository: ${repository_name}"

		# Extract patch paths for the current repository
		patch_list=$("${JQ}" -r --arg repo "$repository_name" '.[$repo].patches[]?' "${PATCH_FILE}")

		# Check if each patch file exists
		for patch_path in $patch_list; do
			if [ -n "$patch_path" ]; then
				echo "Checking patch: $patch_path"
				if [ ! -e "${patch_path}" ]; then
					echo "Error: Patch ${patch_path} is not present in this workspace (${patch_path})."
					echo "This patch is essential for the build. Please check!"
					exit 1
				fi
			fi
		done
	done

	echo "All required patches are present."
}

# Verify if the bsp layer is correctly checkout
bsp_checkout_verification() {
	echo "Checking tag, commit, and branch for each BSP layer"

	cd "${RZ_TARGET_DIR}" || { echo "Failed to change directory to ${RZ_TARGET_DIR}"; exit 1;}
	bsp_layers=$("${JQ}" -r 'keys[]' "${PATCH_FILE}")

	for bsp_layer in $bsp_layers; do
		local expected_branch expected_commit expected_tags
		expected_branch=$("${JQ}" -r --arg repo "${bsp_layer}" '.[$repo].branch // empty' "${PATCH_FILE}")
		expected_commit=$("${JQ}" -r --arg repo "${bsp_layer}" '.[$repo].commit // empty' "${PATCH_FILE}")
		expected_tags=$("${JQ}" -r --arg repo "${bsp_layer}" '.[$repo].tag // empty' "${PATCH_FILE}")
		is_layer_enabled=$("${JQ}" -r --arg repo "$bsp_layer" '.[$repo].enable // empty' "$PATCH_FILE")

		# Only verify the git repositories that have 'enabled: true' setting in the JSON file
		if [ "$is_layer_enabled" = "false" ]; then
			continue
		fi

		cd "${bsp_layer}" || { log_error "Failed to switch to ${bsp_layer}" ; exit 1; }

		# Check if the directory is a Git repository
		if [ ! -d ".git" ]; then
			echo "$bsp_layer is not a Git repository, skipping check."
			cd ..
			continue
		fi

		# Verify the tags if specified
		if [ -n "$expected_tags" ]; then
			current_commit=$(git rev-parse HEAD)
			current_tags=$(git tag --points-at "${current_commit}")

			tag_found=false
			for tag in ${current_tags}; do
				if [ "${tag}" = "${expected_tags}" ]; then
					echo "Tag ${expected_tags} is correctly checked out in ${bsp_layer}."
					tag_found=true
					break
				fi
			done

			if [ "$tag_found" = false ]; then
				echo "Tag mismatch in ${bsp_layer}. Expected ${expected_tags} but not found."
				echo "Checking out to ${expected_tags}"
				clean_repository
				git checkout "${expected_tags}"

				# Need to apply the necessary patches
				apply_patches "${bsp_layer}"

				# Add addtion files after apply the patches
				add_files "$bsp_layer"
			fi

			cd ..
			continue
		fi

		# Verify the commit hash if specified
		if [ -n "${expected_commit}" ]; then
			current_commit=$(git rev-parse HEAD)
			if [ "${current_commit}" = "${expected_commit}" ]; then
				echo "Commit ${expected_commit} is checked out correctly in ${bsp_layer}."
				cd ..
				continue
			else
				echo "Commit mismatch in ${bsp_layer}. Expected ${expected_commit} but found ${current_commit}."
				echo "Checking out to ${expected_commit}"
				clean_repository
				git checkout "${expected_commit}"

				# Need to apply the neccessary patches
				apply_patches "${bsp_layer}"

				# Add addtion files after apply the patches
				add_files $bsp_layer

				cd ..
				continue
			fi
		fi

		# Verify the branch if specified
		if [ -n "$expected_branch" ]; then
			current_branch=$(git rev-parse --abbrev-ref HEAD)
			if [ "$current_branch" = "$expected_branch" ]; then
				echo "Branch $expected_branch is checked out correctly in $bsp_layer."
				cd ..
				continue
			else
				echo "Branch mismatch in ${bsp_layer}. Expected ${expected_branch} but found ${current_branch}."
				echo "Checking out to ${expected_branch}"
				clean_repository
				git checkout "${expected_branch}"

				# Need to apply the neccessary patches
				apply_patches "${bsp_layer}"

				# Add addtion files after apply the patches
				add_files $bsp_layer

				cd ..
				continue
			fi
		fi

		# If none of branch, tag, or commit are specified
		log_warning "WARNING: No tag, commit, or branch specified for $bsp_layer. The existing layer will be used. Please verify that this is acceptable.\033[0m"
		cd .. || { log_error "Failed to return to parent directory"; exit 1; }
	done

	echo ""
}

# Handle missing meta-layer repositories
check_and_clone_missing_layers() {
	cd "${RZ_TARGET_DIR}" || { log_error "Failed to switch to ${RZ_TARGET_DIR}"; exit 1; }

	missing_layers=""
	bsp_layers=$("${JQ}" -r 'keys[]' "$PATCH_FILE")

	# Check for missing meta-layer repositories
	for bsp_layer in $bsp_layers; do
		if [ ! -d "${bsp_layer}" ]; then
			echo "Layer ${bsp_layer} is missing."
			missing_layers="${missing_layers} ${bsp_layer}"
		fi
	done

	# Clone missing meta-layer repositories
	for missing_layer in $missing_layers; do
		local repo_url repo_branch repo_commit repo_type
		repo_url=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].url // empty' "$PATCH_FILE")
		repo_branch=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].branch // empty' "$PATCH_FILE")
		repo_commit=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].commit // empty' "$PATCH_FILE")
		repo_tag=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].tag // empty' "$PATCH_FILE")
		repo_type=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].type // empty' "$PATCH_FILE")
		is_layer_enabled=$("${JQ}" -r --arg repo "$missing_layer" '.[$repo].enable // empty' "$PATCH_FILE")

		# Only clone the git repositories that have 'enabled: true' setting in the JSON file
		if [ "$is_layer_enabled" = "false" ]; then
			continue
		fi

		# If the missing repos is local
		if [ "$repo_type" = "local" ]; then
			check_pkg_require
			unpack_local_repo
			cd "${RZ_TARGET_DIR}/$missing_layer" || { log_error "Failed to change dir ${RZ_TARGET_DIR}/${missing_layer}" ; exit 1; }
		elif [ "$repo_type" = "git" ]; then
			if [ -z "$repo_url" ] || [ "$repo_url" = "null" ]; then
				log_error "Error: No URL specified for $missing_layer. Cannot clone repository. Please verify the 'url' key in $PATCH_FILE."
				exit 1
			fi

			echo "Cloning missing repository for $missing_layer from $repo_url..."
			clone_repo_with_retries "$repo_url" || {
				log_error "Failed to clone repository for $missing_layer. Exiting."
				exit 1
			}

			cd "${missing_layer}" || { log_error "Failed to change dir ${missing_layer}" ; exit; }

			# Checkout tag, commit or branch if specified
			if [ -n "${repo_tag}" ]; then
				git checkout "${repo_tag}"
			elif [ -n "${repo_commit}" ]; then
				git checkout "${repo_commit}"
			elif [ -n "${repo_branch}" ]; then
				git checkout "${repo_branch}"
			else
				echo "Please define a tag, commit, or branch for $repo_name in the $PATCH_FILE or this layer will use default branch"
			fi
		else 
			log_error "Error: Repository type $missing_layer is missing or unrecognized. Please specify 'git' or 'local'."
			exit 1
		fi

		# Apply necessary patches
		apply_patches "${missing_layer}"

		# Add addtion files after apply the patches
		add_files $missing_layer

		cd ..
	done

	echo "All required repositories now exist."
	return 0
}

# Function to clone a repository with a specific branch or tag and retry on failure
clone_repo_with_retries() {
	local url="$1"         # Repository URL
	local max_retries=5    # Maximum number of retries
	local attempt=1        # Initialize attempt count

	# Loop for retry attempts
	while [ ${attempt} -le ${max_retries} ]; do
		echo "Attempting to clone (Attempt ${attempt}/${max_retries})..."

		# Clone the default branch first, then check out once the clone is successful.
		git clone "$url"

		# Capture the exit status of git clone
		CLONE_STATUS=$?

		# Check if the git clone was successful
		if [ ${CLONE_STATUS} -eq 0 ]; then
			echo "Git clone successful!"
			echo "Cloning completed successfully."
			return 0
		else
			echo "Git clone failed (Attempt ${attempt}/${max_retries})."
		fi

		attempt=$((attempt + 1))

		# Wait a bit before retrying
		sleep 2
	done

	echo "Git clone failed after ${max_retries} attempts."
	echo "Error: Cloning failed after multiple attempts."
	exit 1
}

extract_to_meta(){
	local zipfile=$1
	local tarfile=$2
	local tardir=$3

	cd "${WORKSPACE}" || { log_error "Failed to switch to ${WORKSPACE}" ; exit 1; }
	pwd
	unzip "${zipfile}"
	tar -xzf "${tarfile}" -C "${tardir}"
	sync
}

unpack_bsp(){
	local pkg_file="${WORKSPACE}/${REN_LINUX_BSP_PKG}${SUFFIX_ZIP}"
	local zip_dir="${REN_LINUX_BSP_PKG}"

	local bsp="${REN_LINUX_BSP_META}${SUFFIX_TAR}"

	extract_to_meta ${pkg_file} "${zip_dir}/${bsp}" ${RZ_TARGET_DIR}
	rm -fr "${zip_dir}"
}

get_bsp() {
	cd "${RZ_TARGET_DIR}" || { log_error "Failed to switch to ${RZ_TARGET_DIR}" ; exit 1 ;}

	repo_names=$("${JQ}" -r 'keys[]' "$PATCH_FILE")

	# Clone and set up each repository
	for repo_name in $repo_names; do
		local repo_url repo_branch repo_commit repo_type
		repo_url=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].url // empty' "$PATCH_FILE")
		repo_branch=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].branch // empty' "$PATCH_FILE")
		repo_commit=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].commit // empty' "$PATCH_FILE")
		repo_tag=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].tag // empty' "$PATCH_FILE")
		repo_type=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].type // empty' "$PATCH_FILE")
		is_layer_enabled=$("${JQ}" -r --arg repo "$repo_name" '.[$repo].enable // empty' "$PATCH_FILE")

		# Only clone the git repositories that have 'enabled: true' setting in the JSON file
		if [ "$is_layer_enabled" = "false" ]; then
			continue
		fi

		# Only clone the git repositories
		if [ "$repo_type" = "local" ]; then
			unpack_local_repo
			cd "${RZ_TARGET_DIR}/$repo_name" || { log_error "Failed to switch to ${RZ_TARGET_DIR}/${repo_name}" ; exit 1; }
		else
			# Raise an error when a git repo doesn't have the 'url' field set
			if [ -z "$repo_url" ] || [ "$repo_url" = "null" ]; then
				log_error "Error: No URL specified for $repo_name. Cannot clone repository. Please verify the 'url' key in $PATCH_FILE."
				exit 1
			fi

			echo "Cloning and setting up $repo_name from $url"

			clone_repo_with_retries "$repo_url"
			cd "${repo_name}" || { log_error "Failed to switch to ${repo_name}" ; exit 1; }

			# Checkout tag, commit or branch if specified
			if [ -n "$repo_tag" ]; then
				git checkout "$repo_tag"
			elif [ -n "$repo_commit" ]; then
				git checkout "$repo_commit"
			elif [ -n "$repo_branch" ]; then
				git checkout "$repo_branch"
			else
				echo "Please define a tag, commit, or branch for $repo_name in the $PATCH_FILE or this layer will use default branch"
			fi
		fi

		# Apply patches
		apply_patches "$repo_name"

		# Add addtion files after apply the patches
		add_files "$repo_name"

		cd ..
	done

	echo "---------------------- Download completed --------------------------------------"
}

unpack_local_repo() {
	# unpack_gpu
	unpack_codec
}

unpack_gpu() {
	local pkg_file=${WORKSPACE}/${REN_GPU_MALI_LIB_PKG}${SUFFIX_ZIP}
	local zip_dir=${REN_GPU_MALI_LIB_PKG}

	local gpu=${REN_GPU_MALI_LIB_META_FEATURE}${SUFFIX_TAR}

	extract_to_meta "${pkg_file}" "${zip_dir}/${gpu}" "${RZ_TARGET_DIR}"
	rm -fr ${zip_dir}
}

unpack_codec() {
	local pkg_file=${WORKSPACE}/${REN_VEDIO_CODEC_LIB_PKG}${SUFFIX_ZIP}
	local zip_dir=${REN_VEDIO_CODEC_LIB_PKG}

	local codec=${REN_VEDIO_CODEC_LIB_META_FEATURE}${SUFFIX_TAR}

	extract_to_meta "${pkg_file}" "${zip_dir}/${codec}" "${RZ_TARGET_DIR}"
	rm -fr ${zip_dir}

	# RZ/V2H hardware codec: extract meta-rz-codecs of the RZ/V2H AI SDK straight from the SDK zip, renamed to
	# meta-rz-codecs-v2h so that it can sit next to the RZ/G2L one; patches/ and files_to_add/ of
	# meta-rz-features then port it
	pkg_file=${WORKSPACE}/${REN_V2H_SDK_PKG}${SUFFIX_ZIP}
	unzip -p "${pkg_file}" "${REN_V2H_SDK_RECIPE_TAR}" | \
		tar -xz --no-same-owner -C "${RZ_TARGET_DIR}" --wildcards \
			--transform "s,^${REN_V2H_SDK_CODEC_LAYER},${REN_V2H_CODEC_LAYER}," "${REN_V2H_SDK_CODEC_LAYER}/*"
	local rc=("${PIPESTATUS[@]}")
	if [ "${rc[0]}" -ne 0 ] || [ "${rc[1]}" -ne 0 ] || [ ! -f "${RZ_TARGET_DIR}/${REN_V2H_CODEC_LAYER}/conf/layer.conf" ]; then
		log_error "Failed to extract ${REN_V2H_SDK_CODEC_LAYER} from ${REN_V2H_SDK_RECIPE_TAR} in ${pkg_file}"
		exit 1
	fi
	sync
}

# Set or replace a variable in auto.conf
conf_set_variable() {
	local var="$1"
	local val="$2"
	local lconf="${AUTO_CONF_FILE}"

	[ -f "$lconf" ] || touch "$lconf"

	# Remove any existing lines that set the var
	sed -i "/^${var}[[:space:]]*=.*/d" "${lconf}"
	echo "${var} = \"${val}\"" >> "${lconf}"
}

# Clean and create the template variables for parsing the libraries
conf_clean_libraries() {
	local lconf="${AUTO_CONF_FILE}"

	[ -f "$lconf" ] || { log_error "Missing ${lconf}"; exit 1; }
	# Refresh previous lines in the auto.conf
	sed -i '\|^IMAGE_INSTALL:append = " \${USER_IMAGE_ADD}"$|d' "${lconf}"
	sed -i '\|^PACKAGE_EXCLUDE += " \${USER_PACKAGE_EXCLUDE}"$|d' "${lconf}"
	sed -i '\|^BAD_RECOMMENDATIONS += " \${USER_PACKAGE_EXCLUDE}"$|d' "${lconf}"

	echo 'IMAGE_INSTALL:append = " ${USER_IMAGE_ADD}"' >> "${lconf}"
	echo 'PACKAGE_EXCLUDE += " ${USER_PACKAGE_EXCLUDE}"' >> "${lconf}"
	echo 'BAD_RECOMMENDATIONS += " ${USER_PACKAGE_EXCLUDE}"' >> "${lconf}"
}

add_layer() {
	local layer="$1"
	local layer_path

	layer_path="${RZ_TARGET_DIR}/${layer}"
	# Control flag to handle the dependencies of meta-rz-codecs in meta-renesas
	case "${layer_path}" in */meta-rz-codecs) RZ_FEATURE_CODEC="True" ;; esac

	# If this is a real layer (has conf/layer.conf) add it
	if [ -f "${layer_path}/conf/layer.conf" ]; then
		if ! bitbake-layers show-layers 2>/dev/null | grep -Fq "${layer_path}"; then
			if ! bitbake-layers add-layer "${layer_path}" >/dev/null 2>&1; then
				log_warning "Failed to add layer ${layer}"
			fi
		fi
	# If this is a folder that contains sub-layers, add every child layer under it
	elif [ -d "${layer_path}" ]; then
		local child_conf child found
		found=0
		for child_conf in "${layer_path}"/*/conf/layer.conf; do
			[ -f "${child_conf}" ] || continue
			found=1
			child="${child_conf%/conf/layer.conf}"
			if ! bitbake-layers show-layers 2>/dev/null | grep -Fq "${child}"; then
				local out
				if ! out=$(bitbake-layers add-layer "${child}" 2>&1); then
					log_warning "Failed to add layer ${child}: ${out}"
				fi
			fi
			case "${child}" in */meta-rz-codecs) RZ_FEATURE_CODEC="True" ;; esac
		done
		[ "${found}" -eq 1 ] || log_warning "No valid sub-layers found under ${layer}"
	else
		log_warning "Path does not exist or is not a layer: ${layer}"
	fi
}

remove_layer() {
	local layer="$1"
	local layer_path

	layer_path="${RZ_TARGET_DIR}/${layer}"
	# Control flag to handle the dependencies of meta-rz-codecs in meta-renesas
	case "${layer_path}" in */meta-rz-codecs) RZ_FEATURE_CODEC="False" ;; esac

	# If this is a real layer (has conf/layer.conf) remove it
	if [ -f "${layer_path}/conf/layer.conf" ]; then
		if bitbake-layers show-layers 2>/dev/null | grep -Fq "${layer_path}"; then
			if ! bitbake-layers remove-layer "${layer_path}" >/dev/null 2>&1; then
				log_warning "Failed to remove layer ${layer}"
			fi
		fi
	# If this is a folder that contains sub-layers, remove every child layer under it
	elif [ -d "${layer_path}" ]; then
		local child_conf child found
		found=0
		for child_conf in "${layer_path}"/*/conf/layer.conf; do
			[ -f "${child_conf}" ] || continue
			found=1
			child="${child_conf%/conf/layer.conf}"
			if bitbake-layers show-layers 2>/dev/null | grep -Fq "${child}"; then
				if ! bitbake-layers remove-layer "${child}" >/dev/null 2>&1; then
					log_warning "Failed to remove layer ${child}"
				fi
			fi
			case "${child}" in */meta-rz-codecs) RZ_FEATURE_CODEC="False" ;; esac
		done
		[ "${found}" -eq 1 ] || log_warning "No valid sub-layers found under ${layer}"
	else
		log_warning "Path does not exist or is not a layer: ${layer}"
	fi
}

apply_add_remove_layers() {
	local layers_add layers_remove layer
	RZ_FEATURE_CODEC="True"

	# Due to bblayers.conf template in meta-renesas fixated meta-rz-codecs,
	# drop codec layer entry and manage via bitbake-layers instead
	sed -i '/meta-rz-features\/meta-rz-codecs/d' "${RZ_TARGET_DIR}/build/conf/bblayers.conf"

	layers_add=$(${JQ} -r '.features.layers.add[]? // empty' "${LAYER_OVERRIDE_JSON}" | awk 'NF')
	for layer in ${layers_add}; do
		add_layer "${layer}"
	done

	layers_remove=$(${JQ} -r '.features.layers.remove[]? // empty' "${LAYER_OVERRIDE_JSON}" | awk 'NF')
	for layer in ${layers_remove}; do
		remove_layer "${layer}"
	done

	# Control RZ_FEATURE_CODEC in meta-renesas
	if [ "${RZ_FEATURE_CODEC}" = "False" ]; then
		conf_set_variable 'RZ_FEATURE_CODEC' 'False'
	else
		conf_set_variable 'RZ_FEATURE_CODEC' 'True'
	fi
}

# Parse libraries from layer_override.json to handle add/remove
apply_libraries() {
	local ADD_LIBS REMOVE_LIBS
	ADD_LIBS=$(${JQ} -r '.features.libraries?.add[]? // empty' "${LAYER_OVERRIDE_JSON}" | tr '\n' ' ')
	REMOVE_LIBS=$(${JQ} -r '.features.libraries?.remove[]? // empty' "${LAYER_OVERRIDE_JSON}" | tr '\n' ' ')

	# Refresh the template
	conf_clean_libraries

	# Clean and parse variables to the template avoiding duplicates
	conf_set_variable 'USER_IMAGE_ADD' "${ADD_LIBS}"
	conf_set_variable 'USER_PACKAGE_EXCLUDE' "${REMOVE_LIBS}"

	if [ -n "${REMOVE_LIBS}" ]; then
		log_info "Applied library exclusions: ${REMOVE_LIBS}"
	fi
}

apply_gpu_feature() {
	local GPU_MODE
	GPU_MODE=$(${JQ} -r '.features.gpu // "none"' "${LAYER_OVERRIDE_JSON}")
	log_info "GPU mode: ${GPU_MODE}"

	# Control RZ_FEATURE_PANFROST in meta-renesas
	conf_set_variable 'RZ_FEATURE_PANFROST' '0'

	case "${GPU_MODE}" in
		panfrost)
			conf_set_variable 'RZ_FEATURE_PANFROST' '1'
			;;
		mali)
			log_warning "GPU mode 'mali' requested but not supported. Keeping GPU disabled. Use 'panfrost' to enable GPU support."
			;;
		none|"")
			log_info "GPU disabled (mode='none'). To enable GPU, set features.gpu='panfrost'."
			;;
		*)
			log_warning "Unknown GPU mode '${GPU_MODE}'. Keeping GPU disabled."
			;;
	esac
}

setup_conf(){
	# Build RZ
	cd "${RZ_TARGET_DIR}" || { log_error "Failed to switch to ${RZ_TARGET_DIR}" ; exit 1; }
	echo "In yocto. pwd = ${PWD}"
	#source poky/oe-init-build-env
	echo "Env setup completed. pwd = ${PWD}"

	# New style
	TEMPLATECONF=$PWD/meta-renesas/conf/templates/${MACHINE}/ . ./poky/oe-init-build-env build

	# Remove templateconf.cfg as it will reference the old workspace directory when installing the eSDK on another host PC
	rm -f "conf/templateconf.cfg"

	# Check local overrides file
	if [ ! -e "$WORKSPACE/site.conf" ]; then
		echo "Local site.conf file not present in this workspace ($WORKSPACE). Assuming developer default build!"
		if [ -e "../meta-renesas/conf/templates/${MACHINE}/site.conf.sample" ]; then
			# Copy default template overrides file as yocto doesnt copy site.conf.sample
			cp ../meta-renesas/conf/templates/${MACHINE}/site.conf.sample conf/site.conf
		fi
		echo "This build is a common build for RZ Common System. It is not based on any release tag. Target image: ${IMAGE}"
	else
		# Copy local overrides file to yocto build conf folder
		cp "${WORKSPACE}"/site.conf conf/site.conf
		# Read and store revision from site.conf
		site_file="conf/site.conf"
		revision_value=$(grep '^SRCREV_pn-linux-renesas =' "$site_file" | cut -d '=' -f2)
		revision_value=$(echo "$revision_value" | sed 's/"//g')
		echo "This build is based on release tag:$revision_value. Target image: ${IMAGE}"
	fi

	AUTO_CONF_FILE="${RZ_TARGET_DIR}/build/conf/auto.conf"
	export AUTO_CONF_FILE
	
	apply_add_remove_layers
	apply_gpu_feature
	apply_libraries
}

# Main setup
setup() {
	# Check and note down directory locations
	check_and_set_dir "$1"

	log_warning "WARNING: The script will check tags first, then commits, and finally branches if all three are specified. It will check out to the specified tag, commit, or branch as needed."

	check_patch_require

	# if targe directory is not present, we have to create and unpack the contents.
	if [ ! -d "${RZ_TARGET_DIR}" ];then
		check_pkg_require
		mkdir -p "${RZ_TARGET_DIR}"
		#unpack_bsp
		get_bsp
	else
		echo "${RZ_TARGET_DIR} already exists! Checking for any missing layers..."
		check_and_clone_missing_layers
	fi

	bsp_checkout_verification

	echo "Target contents in ${RZ_TARGET_DIR}:"
	(ls "${RZ_TARGET_DIR}")
	echo ""
	echo "Finished preparing the Yocto build source repository for the RZ Common System."
	echo "========================================================================="
}

# Main build-sdk
build_sdk() {
	setup $1

	setup_conf

	# if targe directory is not present, we have to build common before building sdk.
	if [ ! -d "${RZ_TARGET_DIR}/build/tmp/deploy/images" ];then
		echo "This SDK build will start from scratch."
	fi

	case "${IMAGE}" in
		"all-supported-images")
			# If IMAGE is set to 'all-supported-images', build SDK for all images
			echo "Building SDK for all supported images..."

			mapfile -t yocto_images < <(${JQ} -r --arg key "yocto" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${yocto_images[@]}"; do
				log_info "Now building SDK for '${img}'"
				MACHINE=${MACHINE} bitbake ${img} -c populate_sdk_ext
			done

			log_info "Building Yocto-based SDK targeting supported Ubuntu images..."

			MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu -c populate_sdk_ext

			log_info "Finished building SDK for all supported yocto based images."
			log_info "========================================================================"
		;;
		"all-ubuntu-images")
			# If IMAGE is set to 'all-ubuntu-images', build SDK for all ubuntu images
			log_info "Building Yocto-based SDK targeting supported Ubuntu images..."

			MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu -c populate_sdk_ext

			log_info "Finished building SDK for all supported ubuntu based images."
			log_info "========================================================================"
		;;
		"all-yocto-images")
			# If IMAGE is set to 'all-yocto-images', build SDK for all images
			log_info "Building SDK for all supported 'yocto' images..."

			mapfile -t yocto_images < <(${JQ} -r --arg key "yocto" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${yocto_images[@]}"; do
				log_info "Now building SDK for '${img}'"
				MACHINE=${MACHINE} bitbake "${img}" -c populate_sdk_ext
			done

			log_info "Finished building SDK for all supported yocto based images."
			log_info "========================================================================"

		;;
		*)
			# If IMAGE is set to individual images, build SDK for selected images
			log_info "Building SDK for selected image : '${IMAGE}'..."

			# Logic to check for individual yocto or ubuntu image and build only that image
			# Method: Find keys where the target value exists in the array and then use it to setup bitbake command
			mapfile -t image_types < <(${JQ} -r --arg value "${IMAGE}" '.images | to_entries | map(select(.value | index($value) != null)) | .[].key' "${CONFIG_JSON}")
			for entry in "${image_types[@]}"; do
				if [ "${entry}" = "yocto" ]; then
					log_info "Building SDK for ${IMAGE}"
					MACHINE=${MACHINE} bitbake "${IMAGE}" -c populate_sdk_ext
					echo "Finished building SDK for ${IMAGE}"
				elif [ "${entry}" = "ubuntu" ]; then
					log_info "Building Yocto-based SDK targeting supported Ubuntu images..."

					MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu -c populate_sdk_ext

					log_info "Finished building SDK for ${IMAGE}"
				else
					echo "Unidentified entry : ${entry}. skipping."
				fi
			done

			log_info "Finished building SDK for '${IMAGE}'"
			log_info "========================================================================"
		;;
	esac

	deploy_build_assets
	deploy_ubuntu_build_assets
	#output
}

# Main build
build() {
	log_info_header "Commencing 'build'..."
	setup $1

	setup_conf

	case "${IMAGE}" in
		"all-supported-images")
			# If IMAGE is set to 'all-supported-images', build all images
			echo "Building all supported images..."

			# If IMAGE is set to 'all-yocto-images', build all images
			log_info "Building all supported 'yocto' images..."

			mapfile -t yocto_images < <(${JQ} -r --arg key "yocto" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${yocto_images[@]}"; do
				log_info "Now building '${img}'"
				MACHINE=${MACHINE} bitbake ${img}
			done

			log_info "Building all supported 'ubuntu' images..."

			mapfile -t ubuntu_images < <(${JQ} -r --arg key "ubuntu" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${ubuntu_images[@]}"; do
				log_info "Building ${img} now..."

				# Build prerequisite artifacts for the Ubuntu image
				MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu

				# Run the Ubuntu build from the workspace in a subshell so the cwd of the
				# caller (the Yocto build dir, needed by the next bitbake call) is kept.
				# </dev/null stops sudo/bash from consuming the stdin of the caller.
				(
					cd "${WORKSPACE}" || exit 1

					# Call Ubuntu build function to build ubuntu image
					sudo MACHINE="${MACHINE}" IMAGE="${img}" RZ_TARGET_DIR="$RZ_TARGET_DIR" bash -c '
						. ubuntu/setup_ubuntu_environment.sh
						check_yocto_artifacts "${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/rootfs"
						run_ubuntu_build "${IMAGE}"
					' </dev/null
				)
				ubuntu_rc=$?
				if [ "$ubuntu_rc" -ne 0 ]; then
					log_error "Ubuntu build failed for ${img} (exit ${ubuntu_rc}). Stopping."
					exit 1
				fi

				log_info "Finished building ${img}"
			done


			log_info "Finished building all supported yocto based images."
			log_info "========================================================================"
		;;
		"all-ubuntu-images")
			# If IMAGE is set to 'all-ubuntu-images', build all images
			log_info "Building all supported 'ubuntu' images..."

			mapfile -t ubuntu_images < <(${JQ} -r --arg key "ubuntu" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${ubuntu_images[@]}"; do
				log_info "Building ${img} now..."

				# Build prerequisite artifacts for the Ubuntu image
				MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu

				# Run the Ubuntu build from the workspace in a subshell so the cwd of the
				# caller (the Yocto build dir, needed by the next bitbake call) is kept.
				# </dev/null stops sudo/bash from consuming the stdin of the caller.
				(
					cd "${WORKSPACE}" || exit 1

					# Call Ubuntu build function to build ubuntu image
					sudo MACHINE="${MACHINE}" IMAGE="${img}" RZ_TARGET_DIR="$RZ_TARGET_DIR" bash -c '
						. ubuntu/setup_ubuntu_environment.sh
						check_yocto_artifacts "${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/rootfs"
						run_ubuntu_build "${IMAGE}"
					' </dev/null
				)
				ubuntu_rc=$?
				if [ "$ubuntu_rc" -ne 0 ]; then
					log_error "Ubuntu build failed for ${img} (exit ${ubuntu_rc}). Stopping."
					exit 1
				fi

				log_info "Finished building ${img}"
			done

			log_info "Finished building all supported ubuntu based images."
			log_info "========================================================================"
		;;
		"all-yocto-images")
			# If IMAGE is set to 'all-yocto-images', build all images
			log_info "Building all supported 'yocto' images..."

			mapfile -t yocto_images < <(${JQ} -r --arg key "yocto" '.images | .[$key][]' "${CONFIG_JSON}")
			for img in "${yocto_images[@]}"; do
				log_info "Now building '${img}'"
				MACHINE=${MACHINE} bitbake "${img}"
			done

			log_info "Finished building all supported yocto based images."
			log_info "========================================================================"

		;;
		*)
			# If IMAGE is set to individual images, build all images
			log_info "Building selected image : '${IMAGE}'..."

			# Logic to check for individual yocto or ubuntu image and build only that image
			# Method: Find keys where the target value exists in the array and then use it to setup bitbake command
			mapfile -t image_types < <(${JQ} -r --arg value "${IMAGE}" '.images | to_entries | map(select(.value | index($value) != null)) | .[].key' "${CONFIG_JSON}")
			for entry in "${image_types[@]}"; do
				if [ "${entry}" = "yocto" ]; then
					log_info "Building ${IMAGE} for ${entry}"
					MACHINE=${MACHINE} bitbake "${IMAGE}"
					echo "Finished building ${IMAGE}"
				elif [ "${entry}" = "ubuntu" ]; then
					log_info "Building ${IMAGE} now..."

					# Build prerequisite artifacts for the Ubuntu image
					MACHINE=${MACHINE} DISTRO=ubuntu-tiny bitbake renesas-ubuntu

					# Run the Ubuntu build from the workspace in a subshell so the cwd of the
					# caller (the Yocto build dir, needed by the next bitbake call) is kept.
					# </dev/null stops sudo/bash from consuming the stdin of the caller.
					(
						cd "${WORKSPACE}" || exit 1

						# Call Ubuntu build function to build ubuntu image
						sudo MACHINE="${MACHINE}" IMAGE="${IMAGE}" RZ_TARGET_DIR="$RZ_TARGET_DIR" bash -c '
							. ubuntu/setup_ubuntu_environment.sh
							check_yocto_artifacts "${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/rootfs"
							run_ubuntu_build "${IMAGE}"
						' </dev/null
					)
					log_info "Finished building ${IMAGE}"
				else
					echo "Unidentified entry : ${entry}. skipping."
				fi
			done

			log_info "Finished building '${IMAGE}'"
			log_info "========================================================================"
		;;
	esac

	deploy_build_assets
	deploy_ubuntu_build_assets
	#output
}

deploy_build_assets() {
	log_info "Deploying yocto build artifacts"
	local target_dir="${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/host/src/rz-cmn-srp"

	# Check if the src directory already exists
	if [ ! -d "${target_dir}" ];then
		mkdir -p "${target_dir}"
	fi

	# Copy build assets to the src directory
	cp "${PATCH_FILE}" "${target_dir}"
	cp "${CONFIG_JSON}" "${target_dir}"
	cp "${LAYER_OVERRIDE_JSON}" "${target_dir}"
	cp "${JQ}" "${target_dir}"
	cp -r "${TOP_DIR}/patches" "${target_dir}"
	cp -r "${TOP_DIR}/files_to_add" "${target_dir}"
	cp "${TOP_DIR}/rz_builder.sh" "${target_dir}"
	if [ -e "${TOP_DIR}/site.conf" ]; then
		cp "${TOP_DIR}/site.conf" "${target_dir}"
	fi
	cp "${TOP_DIR}/README.md" "${target_dir}"
}

deploy_ubuntu_build_assets() {
	log_info "Deploying ubuntu build artifacts"

	local target_dir="${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/host/src/rz-cmn-srp/ubuntu"

	# Check if the src directory already exists
	if [ ! -d "${target_dir}" ];then
		mkdir -p "${target_dir}"
	fi

	# Copy build assets to the src directory
	cp -r "${TOP_DIR}/ubuntu/config" "${target_dir}"
	cp -r "${TOP_DIR}/ubuntu/docs" "${target_dir}"
	cp -r "${TOP_DIR}/ubuntu/include" "${target_dir}"
	cp -r "${TOP_DIR}/ubuntu/script" "${target_dir}"
	cp "${TOP_DIR}/ubuntu/config.ini" "${target_dir}"
	cp "${TOP_DIR}/ubuntu/setup_ubuntu_environment.sh" "${target_dir}"
	cp "${TOP_DIR}/ubuntu/README.md" "${target_dir}"
}

# Main output
output() {
	export OUTPUT=${WORKSPACE}/output

	if [ ! -d ${OUTPUT} ];then
		mkdir -p ${OUTPUT}
	fi

	# Collect final output
	cd ${OUTPUT}
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/fip-${MACHINE}.srec $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/dtbs/*.dtb $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/README.md $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/env/uEnv.txt $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/Image $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/bl2_bp-${MACHINE}.srec $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/target/images/Flash_Writer_SCIF_${MACHINE}.mot $OUTPUT
	cp ${RZ_TARGET_DIR}/build/tmp/deploy/images/${MACHINE}/${IMAGE}.tar.bz2 $OUTPUT

	echo "The output located at: $OUTPUT"
	ls -la $OUTPUT
	echo
	echo "Finished collecting Yocto build output for the RZ Common System"
	echo "======================================================================"
}

# Main process
echo "PWD=${TOP_DIR}"
echo "Jquerry = ${JQ}"


# Check if jq is installed
if ! command -v ${JQ} >/dev/null 2>&1; then
	echo "Error: ${JQ} shell utility is missing. Please install jq to use this script."
	exit 1
fi

# Validate JSON files early
for f in "${CONFIG_JSON}" "${LAYER_OVERRIDE_JSON}" "${PATCH_FILE}"; do
    if ! ${JQ} empty "$f" 2>/dev/null; then
        log_error "Invalid JSON in: $f"
        ${JQ} . "$f"   # show jq's detailed error
        exit 1
    fi
done

${JQ} -r '.images | del(.static) | .. | arrays | .[]' "${CONFIG_JSON}" > /tmp/build-images.lst
${JQ} -r '.images.static[][0]' "${CONFIG_JSON}" >> /tmp/build-images.lst

image_found=0
#option_error=0
# Iterate over all values in the JSON file
while IFS= read -r value; do
  if [ "${value}" = "${IMAGE}" ]; then
	echo "Image: '${IMAGE}' found in the JSON file."
	image_found=1
	#if build type and sdk is not provided.
	if [ -z "${1}" ] ; then
		guideline
	else
		if [ "${1}" = "build" ]; then
			build $2
		elif [ "${1}" = "build-sdk" ]; then
			build_sdk $2
		else
			echo "Invalid parameter for build type."
			guideline
#			((option_error++))
		fi
	fi
	break
  fi
done < /tmp/build-images.lst

if [ ${image_found} = 0 ]; then
	echo "Value ${IMAGE} not found in the JSON file."
	guideline
fi

exit 1

