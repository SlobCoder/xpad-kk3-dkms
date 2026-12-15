#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONF_FILE="${SCRIPT_DIR}/dkms.conf"
PACKAGE_NAME="xpad-kk3"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
	echo "Please run as root (for example: sudo $0)." >&2
	exit 1
fi

if [[ -f "${CONF_FILE}" ]]; then
	PARSED_NAME="$(sed -nE 's/^PACKAGE_NAME="([^"]+)"$/\1/p' "${CONF_FILE}" | head -n1)"
	if [[ -n "${PARSED_NAME}" ]]; then
		PACKAGE_NAME="${PARSED_NAME}"
	fi
fi

if command -v dkms >/dev/null 2>&1; then
	mapfile -t INSTALLED_VERS < <(
		dkms status 2>/dev/null |
			sed -nE "s|^${PACKAGE_NAME}/([^,/:]+).*|\1|p" |
			sort -u
	)
	for ver in "${INSTALLED_VERS[@]}"; do
		echo "==> Removing ${PACKAGE_NAME}/${ver} from DKMS..."
		dkms remove "${PACKAGE_NAME}/${ver}" --all || true
	done
else
	echo "Warning: \`dkms\` not found; removing source directories only." >&2
fi

rm -rf /usr/src/"${PACKAGE_NAME}"-*

if command -v depmod >/dev/null 2>&1; then
	depmod -a || true
fi

if command -v modprobe >/dev/null 2>&1; then
	echo "==> Reloading stock xpad module..."
	modprobe -r xpad 2>/dev/null || true
	modprobe xpad 2>/dev/null || true
fi

if command -v modinfo >/dev/null 2>&1; then
	echo "==> Current xpad module info:"
	modinfo xpad 2>/dev/null | grep -E '^(filename|version):' || true
fi

echo "==> Uninstalled ${PACKAGE_NAME}."
