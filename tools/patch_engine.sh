#!/usr/bin/env bash

# Apply Kaft's changes to crengine, a submodule of the koreader-base submodule.
# Does nothing when they are already there.

set -eo pipefail

[[ $# -eq 1 ]] || {
    echo "usage: $0 <crengine directory>" 1>&2
    exit 1
}

engine="$1"
patches="$(cd "$(dirname "${BASH_SOURCE[0]}")/../patches" && pwd)"

for patch in "${patches}"/crengine-*.patch; do
    if git -C "${engine}" apply --reverse --check "${patch}" 2>/dev/null; then
        continue
    fi
    echo "[*] Apply $(basename "${patch}")"
    git -C "${engine}" apply "${patch}"
done
