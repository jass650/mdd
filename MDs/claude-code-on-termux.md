# Running Claude Code (and MDD) on Termux

How to get Claude Code working on an Android phone or tablet via Termux, and how to
install MDD alongside it so `/mdd` works from your pocket.

Verified against Claude Code **2.1.220** (1 August 2026). See
[Why plain Termux doesn't work](#why-plain-termux-doesnt-work) if you want the reasoning
before the commands.

---

## Requirements

- **aarch64 (64-bit ARM) device, Android 11 or later.** Android 8–10 works only on a
  pinned older build — see [Older Android](#older-android-8-10).
- **Termux from [F-Droid](https://f-droid.org/packages/com.termux/) or
  [GitHub Releases](https://github.com/termux/termux-app/releases)** — *not* Google Play.
  The Play Store build was abandoned and its package repositories no longer resolve.
- **~2 GB free storage** for the recommended path, ~500 MB for the native path.
- 4 GB+ RAM is comfortable; less will work but expect the OS to kill background sessions.
- A Claude account with Claude Code access (Pro, Max, Team, Enterprise, or a
  pay-as-you-go Console account).

---

## Recommended: proot-distro Ubuntu

This runs Claude Code inside a real glibc userland, so the official installer and every
normal Linux convention behave exactly as documented. It is the boring, reliable option.

### 1. Prepare Termux

```bash
pkg update && pkg upgrade -y
termux-setup-storage            # accept the Android permission prompt
pkg install proot-distro -y
proot-distro install ubuntu
```

### 2. Log in and install Claude Code

```bash
proot-distro login ubuntu
```

Your prompt becomes `root@localhost:~#`. Everything below runs **inside Ubuntu**:

```bash
apt update && apt upgrade -y
apt install -y curl git ripgrep
curl -fsSL https://claude.ai/install.sh | bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
claude
```

First launch opens a browser authentication flow. Complete it on the device and you're in.

### 3. Reach your phone's files

The default login gives Ubuntu its own isolated filesystem. Bind your Termux storage so
you can work on real project directories:

```bash
proot-distro login ubuntu --bind /data/data/com.termux/files/home/storage:/root/storage
```

Add a shortcut to the **Termux-side** `~/.bashrc` so you land in Ubuntu directly:

```bash
echo 'alias ub="proot-distro login ubuntu --bind /data/data/com.termux/files/home/storage:/root/storage"' >> ~/.bashrc
```

### 4. Install MDD

MDD is an npm package, and the Claude Code native installer does **not** bring Node with
it — install Node separately inside Ubuntu. MDD needs Node ≥ 18; Claude Code's own npm
launcher (if you ever use it) wants ≥ 22, so Node 22 is the safe floor:

```bash
apt install -y ca-certificates gnupg
curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
apt install -y nodejs
npm install -g @thedecipherist/mdd
mdd install
```

`mdd install` writes `mdd.md` into `~/.claude/commands/` and the mode files into
`~/.claude/mdd/` — inside the Ubuntu home, which is where Claude Code is also looking.
Start a session with `/mdd` as usual.

---

## Alternative: native Termux with a glibc shim

Lighter (~500 MB, no second distro) and starts faster, but it works by downloading
Anthropic's glibc-linked ARM64 binary and patching its ELF interpreter to run against
Termux's `glibc-runner`. There is a community installer:

```bash
curl -fsSL https://raw.githubusercontent.com/ferrumclaudepilgrim/claude-code-android/main/install.sh -o install.sh
less install.sh     # read it before you run it
bash install.sh
claude
```

Two things to know before you commit to this path:

- **It's third-party.** Anthropic doesn't publish or support an Android build. Read the
  script — it's short.
- **It pins DNS to Google's resolvers** for Claude Code's own lookups, per its README.
  That bypasses a VPN or Pi-hole for those queries. If you route DNS deliberately, use
  the proot path instead.

For MDD on this path, install Node with `pkg install nodejs` and then
`npm install -g @thedecipherist/mdd && mdd install`.

### Older Android (8–10)

Path A is capped at Claude Code 2.1.112 on these versions. Use the project's
`install-pinned.sh` rather than `install.sh`. You will not get current features, and
`mdd` may assume behaviour that build doesn't have.

---

## Why plain Termux doesn't work

Worth understanding, because the failure mode is confusing.

As of 2.1.220 the npm package `@anthropic-ai/claude-code` is a thin launcher — its `bin`
entry points at a native executable, and the actual program ships as platform-specific
optional dependencies (`@anthropic-ai/claude-code-linux-arm64`,
`-linux-arm64-musl`, `-darwin-arm64`, and so on).

The ARM64 Linux package declares `libc: ["glibc"]`. Termux runs on Android's **bionic**
libc, which is neither glibc nor musl, and there is no Android target in the list. So
`npm install -g @anthropic-ai/claude-code` inside Termux either refuses to select a
binary or installs one that cannot execute.

Both paths above solve the same problem in different ways: proot-distro supplies a real
glibc userland; the native path patches the binary to borrow one.

---

## Troubleshooting

### Grep returns nothing, or `spawn .../vendor/ripgrep/arm64-android/rg ENOENT`

Claude Code bundles ripgrep and the bundled build doesn't always run here. Install the
system one and point Claude Code at it:

```bash
apt install -y ripgrep        # Ubuntu path
pkg install ripgrep           # native Termux path
export USE_BUILTIN_RIPGREP=0
```

Put the `export` in your shell rc so it survives new sessions. Note that
[anthropics/claude-code#6415](https://github.com/anthropics/claude-code/issues/6415)
reports `USE_BUILTIN_RIPGREP` being ignored in some releases — if Grep is still dead
after this, that's the known bug rather than your setup.

This one matters more than it looks for MDD: `/mdd audit` and `/mdd scan` lean on Grep
heavily, and a silently-empty Grep reads as "nothing found" rather than as an error.

### Android kills the session mid-build

Long `/mdd build` runs get reaped by the OS when you switch apps. Acquire a wakelock from
the Termux notification drawer, and disable battery optimisation for Termux in Android
settings.

### The Branch Guard hook doesn't fire

`mdd-branch-guard.sh` needs an executable bit and a working `bash` on `PATH`. Inside
proot Ubuntu both are fine. On the native path, confirm with:

```bash
bash ~/.claude/hooks/mdd-branch-guard.sh; echo "exit: $?"
```

### `mdd update` after a patch release

Same as anywhere else — run it in whichever environment holds your `~/.claude`:

```bash
npm install -g @thedecipherist/mdd && mdd update
```

---

## Sources

- [ferrumclaudepilgrim/claude-code-android](https://github.com/ferrumclaudepilgrim/claude-code-android) — native Termux and proot-distro paths
- [anthropics/claude-code#6415](https://github.com/anthropics/claude-code/issues/6415) — `USE_BUILTIN_RIPGREP` ignored
- [Ishabdullah/claude-code-termux](https://github.com/Ishabdullah/claude-code-termux) — background on the npm package losing its bundled CLI
- npm registry metadata for `@anthropic-ai/claude-code` and `@anthropic-ai/claude-code-linux-arm64` — version, `engines`, and `libc` fields quoted above
