#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONF_FILE="${SCRIPT_DIR}/dkms.conf"

ALL_KERNELS=0
KVER="${KVER:-$(uname -r)}"

usage() {
	cat <<'EOF'
Usage: sudo ./install.sh [options]

Options:
  -k, --kernel <kver>  Build and install only for the specified kernel version
                       (default: currently running kernel, or $KVER)
  -a, --all            Build and install for all kernels with installed headers
                       via `dkms autoinstall`
  -h, --help           Show this help message
EOF
}

while (($# > 0)); do
	case "$1" in
	-a | --all)
		ALL_KERNELS=1
		shift
		;;
	-k | --kernel)
		if (($# < 2)); then
			echo "Error: $1 requires a kernel version argument." >&2
			exit 1
		fi
		KVER="$2"
		shift 2
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		echo "Error: unknown option: $1" >&2
		usage >&2
		exit 1
		;;
	esac
done

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
	echo "Please run as root (for example: sudo $0)." >&2
	exit 1
fi

if [[ ! -f "${CONF_FILE}" ]]; then
	echo "Error: missing dkms.conf in ${SCRIPT_DIR}." >&2
	exit 1
fi

PACKAGE_NAME="$(sed -nE 's/^PACKAGE_NAME="([^"]+)"$/\1/p' "${CONF_FILE}" | head -n1)"
PACKAGE_VERSION="$(sed -nE 's/^PACKAGE_VERSION="([^"]+)"$/\1/p' "${CONF_FILE}" | head -n1)"

if [[ -z "${PACKAGE_NAME}" || -z "${PACKAGE_VERSION}" ]]; then
	echo "Error: failed to parse PACKAGE_NAME/PACKAGE_VERSION from ${CONF_FILE}." >&2
	exit 1
fi

if ! command -v dkms >/dev/null 2>&1; then
	cat >&2 <<'EOF'
Error: `dkms` is not installed.
Install DKMS and kernel headers first:
  - Arch / CachyOS:  sudo pacman -S dkms linux-headers
  - Debian / Ubuntu: sudo apt update && sudo apt install dkms linux-headers-$(uname -r)
  - Fedora:          sudo dnf install dkms kernel-devel kernel-headers
  - openSUSE:        sudo zypper install dkms kernel-default-devel
EOF
	exit 1
fi

if ((ALL_KERNELS)); then
	shopt -s nullglob
	HEADER_DIRS=(/lib/modules/*/build)
	shopt -u nullglob
	if ((${#HEADER_DIRS[@]} == 0)); then
		echo "Error: no kernel header directories found under /lib/modules/*/build." >&2
		exit 1
	fi
elif [[ ! -d "/lib/modules/${KVER}/build" ]]; then
	cat >&2 <<EOF
Error: kernel headers not found at /lib/modules/${KVER}/build.
Install matching kernel headers for ${KVER} first:
  - Arch Linux:      sudo pacman -S linux-headers
  - CachyOS:         sudo pacman -S linux-cachyos-headers
  - Debian / Ubuntu: sudo apt install linux-headers-${KVER}
  - Fedora:          sudo dnf install kernel-devel-${KVER} kernel-headers
  - openSUSE:        sudo zypper install kernel-default-devel
EOF
	exit 1
fi

CONFLICTS="$(dkms status 2>/dev/null | grep -E '^(xpad|xpad-noone)/' || true)"
if [[ -n "${CONFLICTS}" ]]; then
	cat >&2 <<EOF
Warning: conflicting DKMS module(s) already registered:
${CONFLICTS}
Remove them first to avoid file collisions (for example: sudo dkms remove xpad/<ver> --all).
EOF
fi

SRC_DEST="/usr/src/${PACKAGE_NAME}-${PACKAGE_VERSION}"

# Remove prior versions of this DKMS package for an idempotent install.
mapfile -t EXISTING_VERS < <(
	dkms status 2>/dev/null |
		sed -nE "s|^${PACKAGE_NAME}/([^,/:]+).*|\1|p" |
		sort -u
)
for ver in "${EXISTING_VERS[@]}"; do
	echo "==> Removing existing ${PACKAGE_NAME}/${ver} from DKMS..."
	dkms remove "${PACKAGE_NAME}/${ver}" --all || true
done
rm -rf /usr/src/"${PACKAGE_NAME}"-*

echo "==> Installing sources to ${SRC_DEST}..."
install -d "${SRC_DEST}"
install -m 0644 "${SCRIPT_DIR}/xpad.c" "${SCRIPT_DIR}/Kbuild" "${SCRIPT_DIR}/Makefile" "${SCRIPT_DIR}/dkms.conf" "${SRC_DEST}/"

echo "==> Registering ${PACKAGE_NAME}/${PACKAGE_VERSION} with DKMS..."
dkms add -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}"

if ((ALL_KERNELS)); then
	echo "==> Building and installing for all kernels with headers..."
	dkms autoinstall
	shopt -s nullglob
	for moddir in /lib/modules/*/build; do
		kver="$(basename "$(dirname "${moddir}")")"
		depmod -a "${kver}" || true
	done
	shopt -u nullglob
else
	echo "==> Building and installing for kernel ${KVER}..."
	dkms build -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}" -k "${KVER}"
	dkms install -m "${PACKAGE_NAME}" -v "${PACKAGE_VERSION}" -k "${KVER}"
	depmod -a "${KVER}"
fi

RUNNING_KVER="$(uname -r)"
if ((ALL_KERNELS)) || [[ "${KVER}" == "${RUNNING_KVER}" ]]; then
	echo "==> Reloading xpad kernel module..."
	modprobe -r xpad 2>/dev/null || true
	if ! modprobe xpad; then
		cat >&2 <<'EOF'
Warning: module built and installed, but `modprobe xpad` failed.
If Secure Boot is enabled ("Key was rejected by service"), enroll DKMS's MOK key:
  sudo mokutil --import /var/lib/dkms/mok.pub
Then reboot and complete MOK enrollment, or disable Secure Boot.
EOF
	else
		echo "==> Active xpad module info:"
		modinfo xpad | grep -E '^(filename|version|parm):' || true
	fi
fi

echo "==> Done. ${PACKAGE_NAME}/${PACKAGE_VERSION} is installed."
