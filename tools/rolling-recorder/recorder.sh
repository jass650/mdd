#!/usr/bin/env bash
#
# The recording loop. Records the microphone in fixed-length chunks, forever,
# pruning anything past the retention window between chunks.
#
# Not meant to be run by hand — `rr start` launches it in the background.
# Run it in the foreground with RR_FOREGROUND=1 to watch it work.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

CHUNK_SECONDS=$(( CHUNK_MINUTES * 60 ))
POLL_SECONDS=5

cleanup() {
    trap - INT TERM EXIT
    termux-microphone-record -q >/dev/null 2>&1
    termux-wake-unlock >/dev/null 2>&1
    rm -f "$PID_FILE" "$CURRENT_FILE"
    log "recorder stopped"
    exit 0
}

record_one_chunk() {
    local ts out waited=0
    ts=$(date '+%Y-%m-%d_%H-%M-%S')
    out="$AUDIO_DIR/$ts.m4a"

    # -l bounds the recording server-side too, so a crashed loop can't leave
    # the microphone running indefinitely.
    if ! termux-microphone-record \
            -f "$out" \
            -l "$CHUNK_SECONDS" \
            -e aac \
            -b "$BITRATE" \
            -r "$SAMPLE_RATE" \
            -c "$CHANNELS" >/dev/null 2>>"$LOG"; then
        log "ERROR: could not start recording (mic permission? another app holding it?) — retrying in 30s"
        sleep 30
        return 1
    fi

    printf '%s' "$out" >"$CURRENT_FILE"

    # Sleep in short steps so `rr stop` takes effect in seconds, not minutes.
    while [ "$waited" -lt "$CHUNK_SECONDS" ]; do
        [ -e "$STOP_FLAG" ] && break
        sleep "$POLL_SECONDS"
        waited=$(( waited + POLL_SECONDS ))
    done

    termux-microphone-record -q >/dev/null 2>&1
    sleep 1
    rm -f "$CURRENT_FILE"

    if [ -s "$out" ]; then
        local bytes
        bytes=$(stat -c %s "$out" 2>/dev/null || echo 0)
        log "saved $(basename "$out")  $(human_size "$bytes")"
    else
        rm -f "$out"
        log "WARN: chunk came back empty, discarded"
    fi
    return 0
}

main() {
    if [ -z "${RR_FOREGROUND:-}" ]; then
        echo $$ >"$PID_FILE"
    fi
    trap cleanup INT TERM EXIT

    rm -f "$STOP_FLAG"
    rotate_log
    log "recorder started  chunk=${CHUNK_MINUTES}m  keep=${KEEP_DAYS}d  ${BITRATE}bps/${SAMPLE_RATE}Hz/${CHANNELS}ch"
    log "writing to $AUDIO_DIR"

    # Holds the CPU awake so recording survives the screen going off.
    termux-wake-lock >/dev/null 2>&1 || log "WARN: could not acquire wake lock"

    while :; do
        [ -e "$STOP_FLAG" ] && { log "stop requested"; break; }
        enforce_disk_budget || break
        prune
        rotate_log
        record_one_chunk
    done

    cleanup
}

main "$@"
