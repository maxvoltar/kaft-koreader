#!/bin/sh
# Kaft: the screens of the start script, for the moments when Kaft itself isn't running (Figma 698:6565).
# Everything here only draws. A screen that fails must never stop an update or a start, so drawing happens
# in subshells, nothing returns a status that matters, and installing doesn't wait for a screen.
#
# Needs KOREADER_DIR.
# An update replaces the files in KOREADER_DIR, so the screens work with copies.

# Copy what drawing needs to $1, a folder in memory where programs can run. $2 is the fbink to use.
ks_setup() {
    KS_DIR="${1}"
    mkdir -p "${KS_DIR}"
    cp -f "${KOREADER_DIR}"/resources/kaft/start/*.ttf "${KS_DIR}/"
    cp -pf "${2}" "${KS_DIR}/fbink"
    chmod 755 "${KS_DIR}/fbink"
    KS_VERSION_FILE="${KOREADER_DIR}/ota/update.version"
    KS_PROGRESS="${KS_DIR}/progress"
} 2>/dev/null

ks_fbink() {
    # No standard input: fbink would wait for text on it.
    "${KS_DIR}/fbink" -q "$@" </dev/null >/dev/null 2>&1
}

# The version of Kaft that is on the reader now.
ks_version() {
    sed -n 's/^return "\([^"]*\)".*/\1/p' "${KOREADER_DIR}/frontend/ui/kaft/version.lua" 2>/dev/null
}

# Design px to screen px. The design is 556 wide.
ks_px() {
    echo $((($1 * KS_UNIT + 278) / 556))
}

# The number called $1 in ks_info, what fbink said, or 0 without one.
ks_value() {
    ks_number="${ks_info#*;"${1}"=}"
    ks_number="${ks_number%%;*}"
    case "${ks_number}" in
        "" | *[!0-9]*) echo 0 ;;
        *) echo "${ks_number}" ;;
    esac
}

# The screen: viewWidth, viewHeight and isSunxi.
ks_measure() {
    ks_info=";$("${KS_DIR}/fbink" -e </dev/null 2>&1)"
    ks_status=$?
    ks_from="fbink"
    viewWidth="$(ks_value viewWidth)"
    viewHeight="$(ks_value viewHeight)"
    isSunxi="$(ks_value isSunxi)"
    if [ "${viewWidth}" -eq 0 ] || [ "${viewHeight}" -eq 0 ]; then
        # On the Kindle Paperwhite 12 that says nothing. Clear the screen without showing it, and ask what was cleared.
        ks_from="clearing"
        ks_info=";$("${KS_DIR}/fbink" -q -b -E -k </dev/null 2>&1)"
        viewWidth="$(ks_value lastRect_Width)"
        viewHeight="$(ks_value lastRect_Height)"
    fi
    if [ "${viewWidth}" -eq 0 ] || [ "${viewHeight}" -eq 0 ]; then
        # What Kaft wrote down the last time it ran.
        ks_from="the last start"
        ks_info=";$(head -n 1 "${KOREADER_DIR}/settings/kaft_screen_size" 2>/dev/null)"
        viewWidth="$(ks_value width)"
        viewHeight="$(ks_value height)"
    fi
    if [ "${viewWidth}" -eq 0 ] || [ "${viewHeight}" -eq 0 ]; then
        # Too small on most readers, but nothing falls off the screen.
        ks_from="nowhere"
        viewWidth=600
        viewHeight=800
    fi
    echo "Kaft start screens: ${viewWidth}x${viewHeight} from ${ks_from}, fbink -e ended with ${ks_status}" >>"${KOREADER_DIR}/crash.log"
    KS_UNIT="${viewWidth}"
    [ "${viewHeight}" -lt "${viewWidth}" ] && KS_UNIT="${viewHeight}"
    if [ "${isSunxi}" = "1" ]; then
        # Every fbink has its own screen buffer there, so each part has to show itself.
        KS_BATCH=""
        KS_WAVEFORM="-W REAGL"
    else
        KS_BATCH="-b"
        KS_WAVEFORM=""
    fi
}

# A centered line: font, size and top in design px, text. "@" is the word Kaft, with its f and t joined.
ks_text() {
    # shellcheck disable=SC2086
    ks_fbink ${KS_BATCH} ${KS_WAVEFORM} -m \
        -t "regular=${KS_DIR}/${1}.ttf,px=$(ks_px "${2}"),top=$((KS_TOP + $(ks_px "${3}")))" -- "${4}"
}

# A plain rectangle in screen px: left, top, width, height, color. $6 says how it shows itself.
ks_rect() {
    [ "${3}" -gt 0 ] || return 0
    # shellcheck disable=SC2086
    ks_fbink ${6} ${KS_WAVEFORM} -k "left=${1},top=${2},width=${3},height=${4}" -B "${5}"
}

# White screen with an icon, "Kaft" and one line under it, centered in the screen without the lowest $3 screen px.
ks_begin() {
    ks_measure
    # shellcheck disable=SC2086
    ks_fbink ${KS_BATCH} -k -f
    KS_TOP=$(((viewHeight - ${3:-0} - $(ks_px 189)) / 2))
    # Placed by hand, because -m centers the ink instead of the icon's box.
    ks_icon=$(ks_px 96)
    # shellcheck disable=SC2086
    ks_fbink ${KS_BATCH} ${KS_WAVEFORM} \
        -t "regular=${KS_DIR}/icons.ttf,px=${ks_icon},top=${KS_TOP},left=$(((viewWidth - ks_icon) / 2))" -- "${1}"
    ks_text title 44 116 "@"
    ks_text label 13 174 "${2}"
}

ks_end() {
    [ -n "${KS_BATCH}" ] && ks_fbink -s -f
}

ks_footer() {
    KS_TOP="${viewHeight}"
    ks_text label 11 -45 "@ $(ks_version)"
}

# One end of the progress bar: "(" or ")", its left in screen px, color.
ks_bar_end() {
    # shellcheck disable=SC2086
    ks_fbink ${4} ${KS_WAVEFORM} -C "${3}" -t "regular=${KS_DIR}/icons.ttf,px=${KS_BAR_H},top=${KS_BAR_Y},left=${2}" -- "${1}"
}

ks_bar() {
    KS_BAR_H=$(($(ks_px 8) / 2 * 2))
    KS_BAR_X=$(ks_px 32)
    KS_BAR_Y=$((viewHeight - $(ks_px 32) - KS_BAR_H))
    KS_BAR_W=$((viewWidth - 2 * KS_BAR_X))
    KS_BAR_END=$((KS_BAR_H / 2))
    KS_BAR_AT=0
    ks_bar_end "(" "${KS_BAR_X}" GRAY9 "${KS_BATCH}"
    ks_rect $((KS_BAR_X + KS_BAR_END)) "${KS_BAR_Y}" $((KS_BAR_W - KS_BAR_H)) "${KS_BAR_H}" GRAY9 "${KS_BATCH}"
    ks_bar_end ")" $((KS_BAR_X + KS_BAR_W - KS_BAR_END)) GRAY9 "${KS_BATCH}"
}

# Fill the bar up to $1 percent. Only the new part is drawn.
ks_bar_fill() {
    ks_to=$((KS_BAR_W * $1 / 100))
    [ "${ks_to}" -gt $((KS_BAR_W - KS_BAR_END)) ] && ks_to=$((KS_BAR_W - KS_BAR_END))
    [ "${ks_to}" -gt "${KS_BAR_AT}" ] || return 0
    if [ "${KS_BAR_AT}" -eq 0 ]; then
        ks_bar_end "(" "${KS_BAR_X}" BLACK ""
        KS_BAR_AT="${KS_BAR_END}"
    fi
    ks_rect $((KS_BAR_X + KS_BAR_AT)) "${KS_BAR_Y}" $((ks_to - KS_BAR_AT)) "${KS_BAR_H}" BLACK ""
    [ "${ks_to}" -gt "${KS_BAR_AT}" ] && KS_BAR_AT="${ks_to}"
    [ "$1" -ge 100 ] && ks_bar_end ")" $((KS_BAR_X + KS_BAR_W - KS_BAR_END)) BLACK ""
}

# unpack writes "\r 45%" for every percent. Looks once a second, until it is stopped or the script is gone.
ks_follow() {
    while kill -0 "$$" 2>/dev/null; do
        sleep 1
        ks_done="$(tail -c 5 "${KS_PROGRESS}" 2>/dev/null)"
        ks_done="${ks_done%%%*}"
        ks_done="${ks_done##*[!0-9]}"
        [ -n "${ks_done}" ] && [ "${ks_done}" -le 100 ] && ks_bar_fill "${ks_done}"
    done
}

# Installing. unpack should write its progress to KS_PROGRESS.
ks_installing() {
    # Not ":", with that a file that can't be written would end the whole script.
    if ! true >"${KS_PROGRESS}"; then
        KS_PROGRESS="/dev/null"
    fi
    (
        # Kaft leaves the version next to the update it downloaded.
        ks_new="$(head -n 1 "${KS_VERSION_FILE}" | tr -cd '0-9A-Za-z.-' | cut -c 1-24)"
        ks_begin I "Installing ${ks_new:+@ }${ks_new:-update}"
        ks_bar
        ks_end
        ks_follow
    ) >/dev/null 2>&1 &
    KS_PID=$!
} 2>/dev/null

# Installed: $1 is the status of unpack.
ks_installed() {
    kill -KILL "${KS_PID}"
    wait "${KS_PID}"
    rm -f "${KS_DIR}/progress" "${KS_VERSION_FILE}"
    if [ "${1}" -eq 0 ]; then
        KS_STATE="updated"
    else
        KS_STATE="failed"
    fi
    # Goes along when the script starts itself again.
    export KS_STATE
    ks_starting
} 2>/dev/null

ks_starting() {
    (
        case "${KS_STATE}" in
            updated) ks_begin L "Updated, starting" ;;
            failed) ks_begin F "Update failed, starting" ;;
            *) ks_begin L "Starting" ;;
        esac
        ks_footer
        ks_end
    )
}

# Right before Kaft starts. $1 is "again" when something else may have drawn since the screen of an update.
ks_start() {
    if [ -z "${KS_STATE}" ] || [ "${1}" = "again" ]; then
        ks_starting
    fi
    unset KS_STATE
    # Kaft then leaves the screen alone until its own is ready.
    export KAFT_START_SCREEN="yes"
}

# Why Kaft crashed: the error in the log of this run, or its last line. $1 is the log, $2 the status of Kaft.
ks_reason() {
    tail -n 200 "${1}" | awk -v status="${2}" '
        /^!!!!/ { error = last = ""; next }
        /^Kaft start screens: / { next }
        sub(/^(\.\/)?luajit: /, "") { error = $0 }
        NF { last = $0 }
        END { print error != "" ? error : "Exit code " status ". " last }'
}

# Crashed: $1 is the line under "Kaft", $2 the log, $3 the status of Kaft.
ks_crashed() {
    unset KAFT_START_SCREEN
    (
        ks_measure
        ks_panel=$(ks_px 142)
        ks_begin F "${1}" "${ks_panel}"
        # Black to the very edge, whatever the rounding did.
        ks_rect 0 $((viewHeight - ks_panel)) "${viewWidth}" "${ks_panel}" BLACK "${KS_BATCH}"
        ks_left=$(ks_px 32)
        # White on black. Naming those colors doesn't work, fbink then swaps them back.
        # shellcheck disable=SC2086
        ks_fbink ${KS_BATCH} ${KS_WAVEFORM} -h \
            -t "regular=${KS_DIR}/heading.ttf,px=$(ks_px 20),top=$((viewHeight - ks_panel + $(ks_px 35))),left=${ks_left},right=${ks_left}" \
            -- "Crash reason:"
        # shellcheck disable=SC2086
        ks_fbink ${KS_BATCH} ${KS_WAVEFORM} -h \
            -t "regular=${KS_DIR}/body.ttf,px=$(ks_px 15),top=$((viewHeight - ks_panel + $(ks_px 69))),bottom=$(ks_px 28),left=${ks_left},right=${ks_left}" \
            -- "$(ks_reason "${2}" "${3}" 2>/dev/null | cut -c 1-300)"
        ks_end
    )
}
