# Shared paths, config loading, and helpers for the rolling recorder.
# Sourced by recorder.sh and rr — not executed directly.

STATE_DIR="${ROLLING_RECORDER_HOME:-$HOME/.rolling-recorder}"
CONFIG_FILE="$STATE_DIR/config"
PID_FILE="$STATE_DIR/recorder.pid"
STOP_FLAG="$STATE_DIR/stop"
CURRENT_FILE="$STATE_DIR/current"
LOG="$STATE_DIR/recorder.log"

# Defaults. Every one of these can be overridden in $CONFIG_FILE.
KEEP_DAYS=30
CHUNK_MINUTES=15
BITRATE=32000
SAMPLE_RATE=22050
CHANNELS=1
MIN_FREE_MB=750
AUDIO_DIR="$HOME/rolling-recorder-audio"

mkdir -p "$STATE_DIR"
# shellcheck disable=SC1090
[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

mkdir -p "$AUDIO_DIR"

log() {
    printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$LOG"
}

# Keep the log from growing without bound across months of running.
rotate_log() {
    [ -f "$LOG" ] || return 0
    local size
    size=$(stat -c %s "$LOG" 2>/dev/null) || return 0
    if [ "$size" -gt 1048576 ]; then
        mv -f "$LOG" "$LOG.1"
        log "log rotated"
    fi
}

recorder_pid() {
    [ -f "$PID_FILE" ] || return 1
    local pid
    pid=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$pid" ] || return 1
    # A stale pid file outlives a killed process; verify before trusting it.
    kill -0 "$pid" 2>/dev/null || return 1
    printf '%s' "$pid"
}

free_mb() {
    df -Pm "$AUDIO_DIR" 2>/dev/null | awk 'NR==2 {print $4}'
}

# Delete recordings past the retention window.
prune() {
    local now cutoff mtime f removed=0
    now=$(date +%s)
    cutoff=$(( now - KEEP_DAYS * 86400 ))
    for f in "$AUDIO_DIR"/*.m4a; do
        [ -e "$f" ] || continue
        mtime=$(stat -c %Y "$f" 2>/dev/null) || continue
        # -le, not -lt: a file landing exactly on the cutoff second is 30 days
        # old and should go, not linger until the next pass.
        if [ "$mtime" -le "$cutoff" ]; then
            rm -f "$f" && removed=$((removed + 1))
        fi
    done
    [ "$removed" -gt 0 ] && log "pruned $removed file(s) older than ${KEEP_DAYS}d"
    return 0
}

# A 30-day window is a promise about time, not about space. If the phone is
# filling up, drop the oldest recordings early rather than wedging the device.
enforce_disk_budget() {
    local free oldest
    free=$(free_mb)
    [ -z "$free" ] && return 0
    while [ "$free" -lt "$MIN_FREE_MB" ]; do
        oldest=$(ls -1t "$AUDIO_DIR"/*.m4a 2>/dev/null | tail -n 1)
        if [ -z "$oldest" ]; then
            log "ERROR: only ${free}MB free and no recordings left to delete — stopping"
            touch "$STOP_FLAG"
            return 1
        fi
        rm -f "$oldest"
        log "low space (${free}MB free): deleted $(basename "$oldest") ahead of schedule"
        free=$(free_mb)
    done
    return 0
}

human_size() {
    local bytes=$1
    awk -v b="$bytes" 'BEGIN {
        split("B KB MB GB TB", u, " ");
        i = 1;
        while (b >= 1024 && i < 5) { b /= 1024; i++ }
        printf (i == 1 ? "%d %s" : "%.1f %s"), b, u[i]
    }'
}
