#!/usr/bin/env bash
#
# One-time setup for the rolling recorder on Termux.
#
#   bash install.sh
#
# Safe to re-run: it will not overwrite an existing config.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${ROLLING_RECORDER_HOME:-$HOME/.rolling-recorder}"
CONFIG_FILE="$STATE_DIR/config"
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  ✓ %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*"; }
die()  { printf '\n\033[1mStopped:\033[0m %s\n\n' "$*"; exit 1; }

# ---------------------------------------------------------------- environment

say "Checking environment"
if [ ! -d "/data/data/com.termux" ]; then
    die "This installer is for Termux on Android. Run it inside the Termux app."
fi
ok "running in Termux"

# ------------------------------------------------------------------ packages

say "Installing packages"
pkg install -y termux-api >/dev/null 2>&1 || warn "pkg install termux-api reported a problem"
if command -v termux-microphone-record >/dev/null 2>&1; then
    ok "termux-api package installed"
else
    die "termux-microphone-record still missing. Run 'pkg install termux-api' and check the output."
fi

# ------------------------------------------------------------------- storage

say "Setting up storage"
if [ ! -d "$HOME/storage" ]; then
    echo "  Android will now ask for file access — tap Allow."
    termux-setup-storage
    sleep 3
fi

if [ -d "$HOME/storage/shared" ]; then
    AUDIO_DIR="$HOME/storage/shared/RollingRecorder"
    ok "using shared storage (visible to your file manager and music player)"
else
    AUDIO_DIR="$HOME/rolling-recorder-audio"
    warn "shared storage unavailable — keeping audio inside Termux at $AUDIO_DIR"
    warn "note: uninstalling Termux would delete these"
fi

mkdir -p "$AUDIO_DIR"
# Keeps the recordings out of your gallery and music app listings.
touch "$AUDIO_DIR/.nomedia"
ok "audio folder: $AUDIO_DIR"

# -------------------------------------------------------------------- config

say "Writing config"
mkdir -p "$STATE_DIR"
if [ -f "$CONFIG_FILE" ]; then
    ok "config already exists, leaving it alone ($CONFIG_FILE)"
else
    cat >"$CONFIG_FILE" <<EOF
# Rolling recorder settings. Edit with:  rr config
# Restart after changing:  rr stop && rr start

# How many days of audio to keep. Anything older is deleted automatically.
KEEP_DAYS=30

# Length of each audio file. Shorter chunks are easier to scrub through;
# longer chunks mean fewer files.
CHUNK_MINUTES=15

# Audio quality. These defaults are tuned for voice and small files.
# Raise BITRATE to 64000 for noticeably richer sound at double the storage.
# If recording fails to start, try SAMPLE_RATE=44100.
BITRATE=32000
SAMPLE_RATE=22050
CHANNELS=1

# Stop recording rather than filling the phone completely.
MIN_FREE_MB=750

# Where the audio lives.
AUDIO_DIR="$AUDIO_DIR"
EOF
    ok "config written to $CONFIG_FILE"
fi

# ------------------------------------------------------------------ commands

say "Installing the rr command"
chmod +x "$SCRIPT_DIR/rr" "$SCRIPT_DIR/recorder.sh"
# Termux has no /usr/bin, so rewrite the shebangs to real paths.
if command -v termux-fix-shebang >/dev/null 2>&1; then
    termux-fix-shebang "$SCRIPT_DIR/rr" "$SCRIPT_DIR/recorder.sh" >/dev/null 2>&1
fi
mkdir -p "$PREFIX/bin"
ln -sf "$SCRIPT_DIR/rr" "$PREFIX/bin/rr"
ok "you can now run 'rr' from anywhere"

# --------------------------------------------------------------- smoke test

say "Testing the microphone (5 seconds)"
TEST_FILE="$STATE_DIR/mic-test.m4a"
rm -f "$TEST_FILE"
# shellcheck disable=SC1090
. "$CONFIG_FILE"
if termux-microphone-record -f "$TEST_FILE" -l 5 -e aac \
        -b "$BITRATE" -r "$SAMPLE_RATE" -c "$CHANNELS" >/dev/null 2>&1; then
    echo "  Say something..."
    sleep 7
    termux-microphone-record -q >/dev/null 2>&1
    sleep 1
    if [ -s "$TEST_FILE" ]; then
        ok "microphone works ($(stat -c %s "$TEST_FILE") bytes captured)"
        echo "  Play it back with: termux-media-player play $TEST_FILE"
    else
        warn "recording produced an empty file"
        warn "check that Termux:API has microphone permission in Android settings"
        warn "if it persists, set SAMPLE_RATE=44100 in $CONFIG_FILE"
    fi
else
    warn "could not start a test recording"
    warn "make sure the Termux:API *app* is installed from the same source as Termux"
fi

# ----------------------------------------------------------------- finish up

say "Done"
cat <<'EOF'
Two things Android needs from you before this will run all day:

  1. Battery — Android Settings → Apps → Termux → Battery → Unrestricted.
     Without this, Android will kill the recorder within the hour.

  2. Leave the Termux notification alone. Swiping it away kills the process.

Then:

  rr start     begin recording
  rr status    check on it
  rr list      see what you've captured
  rr play      listen to the most recent chunk
  rr stop      stop

EOF
