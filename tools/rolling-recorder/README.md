# Rolling Recorder — Android

A long-running voice recorder for your phone that keeps **real audio files you can play back**, and deletes anything older than 30 days on its own.

Everything stays on the phone. Nothing is uploaded, no account, no service, no transcription server. The recordings are ordinary `.m4a` files in a folder you can browse.

This exists because meeting-notes tools like Granola throw the audio away after transcribing it. If you want to *hear yourself* — not read yourself — you need the audio.

---

## How it works

A shell script records the microphone in 15-minute chunks, one after another, forever. Between chunks it checks the folder and deletes anything past the retention window. That's the whole design. There's no database and no background service to go wrong — if the script dies, recording stops, and nothing is corrupted because each chunk is a complete file the moment it closes.

Chunks matter for a practical reason: a crash costs you at most 15 minutes, and scrubbing to a moment in a 15-minute file is a lot easier than in an 8-hour one.

---

## Setup

### 1. Install Termux — from F-Droid, not the Play Store

Termux is a Linux terminal for Android. **The Play Store version is abandoned and its API package does not work.** Get both apps from F-Droid:

- [Termux](https://f-droid.org/en/packages/com.termux/)
- [Termux:API](https://f-droid.org/en/packages/com.termux.api/)

Install **both**, and both from F-Droid. Android refuses to let two apps talk to each other unless they were signed by the same key, so a Play Store Termux paired with an F-Droid Termux:API will fail in confusing ways.

### 2. Get this folder onto the phone

Open Termux and run:

```bash
pkg install git
git clone https://github.com/TheDecipherist/mdd.git
cd mdd/tools/rolling-recorder
bash install.sh
```

The installer asks for storage permission, writes your config, installs the `rr` command, and finishes with a 5-second microphone test so you find out immediately if something's wrong.

### 3. Tell Android to leave it alone

This is the step people skip, and then the recorder mysteriously stops after 40 minutes.

- **Android Settings → Apps → Termux → Battery → Unrestricted**
- Grant **Termux:API** the microphone permission when asked
- **Don't swipe away the Termux notification.** That notification is the process. Dismissing it kills the recording.

---

## Using it

```bash
rr start      # begin recording
rr status     # running? how much stored? how much room left?
rr list       # the 20 most recent chunks
rr play       # play the most recent chunk
rr play 4     # play the 4th from the list
rr stop       # stop
```

`rr status` looks like this:

```
State      recording (pid 8412)
Current    2026-08-02_14-30-00.m4a
Retention  30 days
Recordings 96  (1.4 GB)
Oldest     2026-07-14 09:12
Newest     2026-08-02 14:30
Free space 22.8 GB
Folder     /data/data/com.termux/files/home/storage/shared/RollingRecorder
```

Recordings land in `RollingRecorder` on your internal storage, so any file manager or music player on the phone can open them. A `.nomedia` file in that folder keeps them out of your gallery and music app listings — they're yours to go find, not something that shows up when a friend scrolls your photos.

---

## Settings

`rr config` opens the config file. Defaults:

| Setting | Default | Meaning |
|---|---|---|
| `KEEP_DAYS` | `30` | Delete recordings older than this |
| `CHUNK_MINUTES` | `15` | Length of each audio file |
| `BITRATE` | `32000` | Audio quality in bits per second |
| `SAMPLE_RATE` | `22050` | Samples per second |
| `CHANNELS` | `1` | Mono. Stereo doubles the size for no gain on a phone mic |
| `MIN_FREE_MB` | `750` | Stop recording rather than fill the phone |

Restart after changing anything: `rr stop && rr start`

### Storage

`rr space` does this math for you, but roughly, at the default 32 kbps:

| Usage | Per day | Over 30 days |
|---|---|---|
| 8 hours a day | ~110 MB | **~3.2 GB** |
| 24 hours a day | ~330 MB | **~9.7 GB** |

Even recording round the clock, a full 30 days costs about 10 GB. That fits on most phones without much thought.

Which means you have room to spend: if 32 kbps sounds thin and you want to hear your actual tone, set `BITRATE=64000`. That doubles the table above — roughly 6.4 GB for 8 hours a day, 19 GB for 24 — and sounds considerably better. Given that hearing yourself clearly is the whole point, this is worth trying.

**The retention window is a promise about time, not about space.** If free space drops below `MIN_FREE_MB`, the recorder deletes the oldest recordings early rather than wedging your phone. It logs every time it does this, so `rr log` will tell you if you're losing days you meant to keep.

---

## Start automatically on boot

Optional. Install [Termux:Boot](https://f-droid.org/en/packages/com.termux.boot/) from F-Droid, open it once, then:

```bash
mkdir -p ~/.termux/boot
cat > ~/.termux/boot/rolling-recorder <<'EOF'
#!/data/data/com.termux/files/usr/bin/sh
termux-wake-lock
rr start
EOF
chmod +x ~/.termux/boot/rolling-recorder
```

Think about whether you want this. Recording that starts itself is recording you might forget is running — which matters if you intend to tell people.

---

## Troubleshooting

**Recording stops after an hour.** Battery optimization. Settings → Apps → Termux → Battery → Unrestricted.

**"could not start recording" in the log.** Usually one of: Termux:API app not installed, installed from a different source than Termux, or missing microphone permission. Check Settings → Apps → Termux:API → Permissions.

**Chunks come back empty.** Another app may be holding the microphone — phone calls and some voice assistants take exclusive control. Also try `SAMPLE_RATE=44100`; a few devices reject 22050.

**Nothing plays.** `rr play` uses `termux-media-player`. Failing that, open the `RollingRecorder` folder in any file manager and tap a file.

**"termux-microphone-record: command not found" — and you're at a `root@localhost` prompt.** You're inside `proot-distro`. The `termux-*` commands don't cross that boundary: inside a proot container you lose the bridge to the Termux:API app, and with it the microphone. On Android 15 and newer this is especially firm. Run `exit` to get back to plain Termux and start the recorder there.

You do not need root for any of this. Termux already owns its whole prefix — `pkg install` needs no sudo, and the recorder only ever writes to your own storage.

**Check what happened:** `rr log` shows the last 30 lines. Every chunk saved, every file pruned, and every error is in there with a timestamp.

---

## Before you record other people

You said you'd tell everyone in the room, which is the right instinct and worth keeping to. Roughly a dozen US states require consent from **every** person in a conversation, not just one — and a phone in your pocket recording all day will pick up people who never had the chance to object. Announcing it isn't a formality; it's the thing that keeps you on the right side of it.

Two habits that make this easy: keep the retention window short, and delete a chunk on the spot if someone asks you to. `rr list`, find it by time, `rm` it.
