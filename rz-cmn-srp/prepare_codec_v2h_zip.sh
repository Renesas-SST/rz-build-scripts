#!/bin/bash
# Build the RZ/V2H codec package zip used by rz_builder.sh, in the same layout as the
# RZ/G2L and RZ/V2L package RTK0EF0045Z15001ZJ-v1.1.0_EN.zip:
#
#   RTK0EF0180F08000SJ-v8.00_codec.zip
#   `-- RTK0EF0180F08000SJ-v8.00_codec/
#       |-- meta-rz-features_codec_v2h_v8.00.tar.gz   (meta-rz-features/meta-rz-codecs-v2h/...)
#       `-- README.txt
#
# The tarball holds the codec layer of the RZ/V2H AI SDK v8.00 (meta-rz-features/meta-rz-codecs in
# rzv2h_ai-sdk_yocto_recipe_v8.00.tar.gz) unmodified. Only the top directory is renamed to
# meta-rz-codecs-v2h, so that it can sit next to the RZ/G2L / RZ/V2L layer meta-rz-codecs.
# rz_builder.sh extracts it and then applies patches/meta-rz-features/meta-rz-codecs-v2h and
# files_to_add/meta-rz-features/meta-rz-codecs-v2h, as it does for the RZ/G2L / RZ/V2L layer.
#
# usage: prepare_codec_v2h_zip.sh <RTK0EF0180F08000SJ_linux-src.zip> [output directory]
# The SDK zip must be downloaded from Renesas (click-through license). The result is a
# proprietary package: it is ignored by git and must not be redistributed.
set -euo pipefail

SDK_ZIP=${1:?usage: $0 RTK0EF0180F08000SJ_linux-src.zip [output directory]}
OUT_DIR=${2:-$(pwd)}

PKG="RTK0EF0180F08000SJ-v8.00_codec"
TAR="meta-rz-features_codec_v2h_v8.00.tar.gz"
SDK_RECIPE_TAR="rzv2h_ai-sdk_yocto_recipe_v8.00.tar.gz"
SDK_LAYER="meta-rz-features/meta-rz-codecs"
V2H_LAYER="meta-rz-features/meta-rz-codecs-v2h"

[ -f "${SDK_ZIP}" ] || { echo "Cannot find ${SDK_ZIP}" >&2; exit 1; }
mkdir -p "${OUT_DIR}"
OUT_DIR=$(cd "${OUT_DIR}" && pwd)

WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT

echo "Extracting ${SDK_LAYER} from ${SDK_RECIPE_TAR}"
mkdir "${WORK}/sdk"
unzip -p "${SDK_ZIP}" "${SDK_RECIPE_TAR}" | tar -xz -C "${WORK}/sdk" --wildcards "${SDK_LAYER}/*"
[ -f "${WORK}/sdk/${SDK_LAYER}/conf/layer.conf" ] || { echo "${SDK_LAYER} not found in ${SDK_RECIPE_TAR}" >&2; exit 1; }

mkdir -p "${WORK}/${PKG}"
# Fixed owner and timestamps keep the archive reproducible for the same SDK package
tar -C "${WORK}/sdk" --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-01-01 00:00:00' \
	--transform "s,^${SDK_LAYER},${V2H_LAYER}," \
	-czf "${WORK}/${PKG}/${TAR}" "${SDK_LAYER}"

SDK_SHA=$(sha256sum "${SDK_ZIP}" | cut -d' ' -f1)
cat > "${WORK}/${PKG}/README.txt" <<EOF
RZ/V2H hardware codec package for rz_builder.sh (rz-cmn)

Built from : $(basename "${SDK_ZIP}")  (RZ/V2H AI SDK v8.00, sha256 ${SDK_SHA})
Contents   : ${TAR}
             ${V2H_LAYER}/  = ${SDK_LAYER} of ${SDK_RECIPE_TAR}, unmodified except for the
             directory name (UVCS kernel package v4.3.4.0, OMX codec package v4.3.4.0 for H.264/H.265,
             DRP library and firmware, DRP kernel module sources)
Use        : copy the zip next to rz_builder.sh and run it; patches/ and files_to_add/ of the repository
             (meta-rz-features/meta-rz-codecs-v2h) adapt the layer to styhead, Linux 6.18 and the rz-cmn machine.
License    : proprietary Renesas software under the click-through license of the SDK package.
             Do not commit or redistribute this archive.
EOF

rm -f "${OUT_DIR}/${PKG}.zip"
(cd "${WORK}" && zip -q -r "${OUT_DIR}/${PKG}.zip" "${PKG}")
echo "Created ${OUT_DIR}/${PKG}.zip"
sha256sum "${OUT_DIR}/${PKG}.zip"
