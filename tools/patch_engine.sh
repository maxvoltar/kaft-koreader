#!/usr/bin/env bash

# Apply Kaft's changes to koreader-base, a submodule, and to crengine, a submodule of it.
# Does nothing when they are already there. (kobo-usbms.patch is applied by koreader-base's own build.)

set -eo pipefail

[[ $# -eq 1 ]] || {
    echo "usage: $0 <koreader-base directory>" 1>&2
    exit 1
}

base="$1"
patches="$(cd "$(dirname "${BASH_SOURCE[0]}")/../patches" && pwd)"

apply_patches() {
    local directory="$1" patch
    shift
    for patch in "$@"; do
        if git -C "${directory}" apply --reverse --check "${patch}" 2>/dev/null; then
            continue
        fi
        echo "[*] Apply $(basename "${patch}")"
        git -C "${directory}" apply "${patch}"
    done
}

apply_patches "${base}" "${patches}"/base-*.patch
apply_patches "${base}/thirdparty/kpvcrlib/crengine" "${patches}"/crengine-*.patch
