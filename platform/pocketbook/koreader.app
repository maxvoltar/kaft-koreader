#!/bin/sh

# Work around PocketBook firmware 6.11.1480 rejecting executable-stack system libraries.
# See https://github.com/koreader/koreader/issues/15720#issuecomment-5059698020
export GLIBC_TUNABLES="${GLIBC_TUNABLES}${GLIBC_TUNABLES:+:}glibc.rtld.execstack=2"

export LC_ALL="en_US.UTF-8"

UNPACK_DIR='/mnt/ext1'
# Kaft: "kaft.app" starts the folder "kaft" next to it. Any other name starts "koreader".
if [ -z "${KAFT_APP}" ]; then
    case "${0##*/}" in
        [Kk]aft.app) export KAFT_APP="kaft" ;;
        *) export KAFT_APP="koreader" ;;
    esac
fi
# KOReader's working directory.
KOREADER_DIR="${UNPACK_DIR}/applications/${KAFT_APP}"

# Relocalize ourselves to /tmp: this is used by KOReader to detect if the
# original script has changed after an update (requiring a complete restart
# from the parent launcher).
# Kaft: everything in /tmp carries our name, so KOReader can run next to us.
if [ "$(dirname "${0}")" != '/tmp' ]; then
    cp -pf "${0}" "/tmp/${KAFT_APP}.app"
    chmod 777 "/tmp/${KAFT_APP}.app"
    exec "/tmp/${KAFT_APP}.app" "$@"
fi

# load our own shared libraries if possible, solely because we don't control InkView, and we'd rather not it have load duplicate system libs...
# (We handle this via DT_RPATH for our own stuff).
export LD_LIBRARY_PATH="${KOREADER_DIR}/libs${LD_LIBRARY_PATH+:}${LD_LIBRARY_PATH}"

# file through which we communicate instanced opens
export KO_PATH_OPEN_BOOK="/tmp/.${KAFT_APP}.open"

# check for and notify a running instance
INSTANCE_PID=$(cat "/tmp/${KAFT_APP}.pid" 2>/dev/null)
if [ "${INSTANCE_PID}" != "" ] && [ -e "/proc/${INSTANCE_PID}" ]; then
    echo "$@" >"${KO_PATH_OPEN_BOOK}"
    exec $(if [ -f "/usr/bin/iv2sh" ]; then echo /usr/bin/iv2sh; else echo /ebrmain/bin/iv2sh; fi) SetActiveTask "${INSTANCE_PID}" 0
fi

# try to bring in raw device input (on rooted devices)
/mnt/secure/su /bin/chmod 644 /dev/input/*

# we're first, so publish our instance
echo $$ >"/tmp/${KAFT_APP}.pid"

# Kaft: the screens while installing and starting. Without them everything else still has to work.
if [ -f "${KOREADER_DIR}/resources/kaft/start/screens.sh" ]; then
    # shellcheck source=/dev/null
    . "${KOREADER_DIR}/resources/kaft/start/screens.sh"
else
    KS_PROGRESS="/dev/null"
    ks_setup() { :; }
    ks_installing() { :; }
    ks_installed() { :; }
    ks_start() { :; }
    ks_crashed() { :; }
fi
# shellcheck disable=SC2034
KS_SHARED="yes"
ks_setup /tmp/kaft-start "${KOREADER_DIR}/fbink"

# update to new version from OTA directory
ko_update_check() {
    NEWUPDATE="${KOREADER_DIR}/ota/update.tar.xz"
    if [ -f "${NEWUPDATE}" ]; then
        ks_installing
        # Keep a copy of the old manifest for cleaning leftovers later.
        : >/tmp/package.index.old # stays empty on a first install
        [ -f "${KOREADER_DIR}/ota/package.index" ] && sed 's,^../,,' "${KOREADER_DIR}/ota/package.index" >/tmp/package.index.old
        # An update holds "koreader.app" and a folder "koreader". For "kaft", it is unpacked through a link
        # with that name instead, in memory: the storage can't hold links.
        unpack_to="${UNPACK_DIR}"
        if [ "${KAFT_APP}" != "koreader" ]; then
            unpack_to="/tmp/kaft-unpack"
            mkdir -p "${unpack_to}/applications"
            ln -sfn "${KOREADER_DIR}" "${unpack_to}/applications/koreader"
        fi
        (cd "${unpack_to}" && "${KOREADER_DIR}/unpack" -X "${NEWUPDATE}" >"${KS_PROGRESS}")
        fail=$?
        if [ "${fail}" -eq 0 ] && [ "${KAFT_APP}" != "koreader" ]; then
            cp -f "${unpack_to}/applications/koreader.app" "${UNPACK_DIR}/applications/${KAFT_APP}.app"
            fail=$?
        fi
        # Cleanup behind us...
        if [ "${fail}" -eq 0 ]; then
            # Cleanup leftovers from previous install.
            sed 's,^../,,' "${KOREADER_DIR}/ota/package.index" >/tmp/package.index.new
            (cd "${unpack_to}" && grep -xvFf /tmp/package.index.new /tmp/package.index.old | xargs -r rm -vf)
        fi
        ks_installed "${fail}"
        rm -f /tmp/package.index.old /tmp/package.index.new "${NEWUPDATE}" # always purge newupdate to prevent update loops
        # Ensure everything is flushed to disk before we restart. This *will* stall for a while on slow storage!
        sync
    fi
}

# Kaft: the PocketBook ends every app when it turns off, or when a computer takes over the storage. Sometimes at once
# (SIGKILL), and that isn't a crash. But it also happens when memory runs out. So let go of the storage and see if it goes.
ended_by_system() {
    [ "${1}" -eq 137 ] || [ "${1}" -eq 143 ] || return 1
    cd / || return 1
    waited=0
    while [ "${waited}" -lt 10 ]; do
        sleep 1
        [ -f "${KOREADER_DIR}/reader.lua" ] || return 0
        waited=$((waited + 1))
    done
    ! cd "${KOREADER_DIR}"
}

# we're always starting from our working directory
cd ${KOREADER_DIR} || exit

# export dict directory
export STARDICT_DATA_DIR="data/dict"

# we keep at maximum 500K worth of crash log
if [ -e crash.log ]; then
    tail -c 500000 crash.log >crash.log.new
    mv -f crash.log.new crash.log
fi

export KO_EXIT_CODE="/tmp/.${KAFT_APP}.exit"
CRASH_COUNT=0
CRASH_TS=0
CRASH_PREV_TS=0
# List of supported special return codes
KO_RC_RESTART=85
#KO_RC_USBMS=86
# Ensure a clean slate on startup
rm -f "${KO_EXIT_CODE}"
RETURN_VALUE=${KO_RC_RESTART}
while [ "${RETURN_VALUE}" -ne 0 ]; do
    if [ "${RETURN_VALUE}" -eq ${KO_RC_RESTART} ]; then
        # Do an update check now, so we can actually update KOReader via the "Restart KOReader" menu entry ;).
        ko_update_check
    fi

    # When it crashes over and over, leave the reason on screen.
    if [ "${CRASH_COUNT}" -le 1 ]; then
        ks_start
    fi

    ./reader.lua "$@" >>crash.log 2>&1
    CHILD_STATUS=$?

    # Account for the fact a hard crash may have prevented the KO_EXIT_CODE file from being written to...
    if [ -f "${KO_EXIT_CODE}" ]; then
        RETURN_VALUE="$(cat ${KO_EXIT_CODE})"
        rm -f "${KO_EXIT_CODE}"
    elif ended_by_system "${CHILD_STATUS}"; then
        RETURN_VALUE=0
    else
        # If we couldn't find it, something went horribly wrong ;).
        RETURN_VALUE=42
    fi

    # Did we crash?
    if [ "${RETURN_VALUE}" -ne 0 ] && [ "${RETURN_VALUE}" -ne ${KO_RC_RESTART} ]; then
        # Increment the crash counter
        # shellcheck disable=SC2003
        CRASH_COUNT="$(expr "${CRASH_COUNT}" + 1)"
        CRASH_TS="$(date +'%s')"
        # Reset it to a first crash if it's been a while since our last crash...
        # shellcheck disable=SC2003
        if [ "$(expr "${CRASH_TS}" - "${CRASH_PREV_TS}")" -ge 20 ]; then
            CRASH_COUNT=1
        fi

        # Check if the user requested to always abort on crash
        if grep -q '\["dev_abort_on_crash"\] = true' 'settings.reader.lua' 2>/dev/null; then
            ALWAYS_ABORT="true"
            # In which case, make sure we pause on *every* crash
            CRASH_COUNT=1
        else
            ALWAYS_ABORT="false"
        fi

        # Kaft: say so on screen, with the reason. The rest is in crash.log.
        if [ "${ALWAYS_ABORT}" = "true" ] || [ "${CRASH_COUNT}" -ge 5 ]; then
            ks_crashed "Crashed" crash.log "${RETURN_VALUE}"
        else
            ks_crashed "Crashed, starting" crash.log "${RETURN_VALUE}"
        fi

        # Cue a lemming's faceplant sound effect!

        {
            echo "!!!!"
            echo "Uh oh, something went awry... (Crash n°${CRASH_COUNT}: $(date +'%x @ %X'), ended with ${CHILD_STATUS})"
        } >>crash.log 2>&1
        if [ "${CRASH_COUNT}" -lt 5 ] && [ "${ALWAYS_ABORT}" = "false" ]; then
            echo "Attempting to restart KOReader . . ." >>crash.log 2>&1
            echo "!!!!" >>crash.log 2>&1
        fi

        # Pause a bit if it's the first crash in a while, so that it actually has a chance of getting noticed ;).
        if [ "${CRASH_COUNT}" -eq 1 ]; then
            sleep 15
        fi
        # Cycle the last crash timestamp
        CRASH_PREV_TS=${CRASH_TS}

        # But if we've crashed more than 5 consecutive times, exit, because we wouldn't want to be stuck in a loop...
        # NOTE: No need to check for ALWAYS_ABORT, CRASH_COUNT will always be 1 when it's true ;).
        if [ "${CRASH_COUNT}" -ge 5 ]; then
            echo "Too many consecutive crashes, aborting . . ." >>crash.log 2>&1
            echo "!!!! ! !!!!" >>crash.log 2>&1
            break
        fi

        # If the user requested to always abort on crash, do so.
        if [ "${ALWAYS_ABORT}" = "true" ]; then
            echo "Aborting . . ." >>crash.log 2>&1
            echo "!!!! ! !!!!" >>crash.log 2>&1
            break
        fi
    else
        # Reset the crash counter if that was a sane exit/restart
        CRASH_COUNT=0
    fi
done

rm -f "/tmp/${KAFT_APP}.pid"

# Kaft: only what we started ourselves, as KOReader's process has the same name.
for pid in $(pidof reader.lua 2>/dev/null); do
    if [ "$(cd "/proc/${pid}/cwd" 2>/dev/null && pwd -P)" = "${KOREADER_DIR}" ]; then
        kill -TERM "${pid}"
    fi
done

exit "${RETURN_VALUE}"
