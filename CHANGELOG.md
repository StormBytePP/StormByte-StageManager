# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]
[Unreleased]: https://github.com/StormBytePP/StormByte-StageManager/compare/3.2.0...HEAD

## [3.2.0] - 2026-11-30

### Added

- Detect Gentoo and non-Gentoo Linux stages for `use`, `update` and `rebase`.

### Changed

- Disable Gentoo-specific cache integration, mounts, initialization and
  cleanup for non-Gentoo stages while preserving their temporary files and
  logs. Explicit extra bind mounts remain available.
- Validate Gentoo-specific configuration only when a Gentoo stage is selected.

[3.2.0]: https://github.com/StormBytePP/StormByte-StageManager/compare/3.1.0...3.2.0

## [3.1.0] - 2026-11-28

### Added

- Add unattended `update <stage> <portage|apt>` with save-on-success and
  discard-on-update-failure.

### Changed

- Run `env-update` and source `/etc/profile` on chroot entry, warning and
  continuing if either fails.

### Fixed

- Start chroot sessions with a clean environment so host shell compiler and
  cache settings do not leak into the stage.
- Write standard zstd frames instead of pzstd's skippable-frame prefix, so
  archive-detecting tools such as Buildah recognize newly saved and converted
  stages. Existing pzstd archives remain readable.

[3.1.0]: https://github.com/StormBytePP/StormByte-StageManager/compare/3.0.0...3.1.0

## [3.0.0] - 2026-11-28

### Fixed

- Offer to save or discard changes after a nonzero chroot shell exit instead
  of treating the last command's status as a failed chroot; preserve the tree
  if a decision cannot be obtained.
- Stop advertising Gentoo stage profiles whose indexes are not currently published,
  and report those profiles as unavailable instead of retrying a 404.
- Extract the verified contents of signed Gentoo indexes and DIGESTS before
  parsing them; GnuPG's `gpgv` verifies clear-signed files without writing them.
- Preserve environment overrides across configuration loading; explicit
  `*_OVERRIDE` values take precedence, including in Bash completion.
- Preserve the extracted stage, including its tmpfs or zram mount, when saving
  fails and report its recovery path instead of deleting unsaved work.
- Save `use` changes to the selected archive and write `convert` output beside
  it, including for stages in subdirectories or outside the stage folder.
- Reject existing `rebase` destinations before entering the chroot and install
  the new archive without overwriting a destination created concurrently.
- Fail archive and cache packing when files cannot be read instead of silently
  accepting an incomplete archive.
- Give each stage save its own temporary archive and only clean up temporaries
  created by the current process.
- Retain the interrupted archive's temporary path while releasing shared caches
  so cache packing cannot hide it from emergency cleanup.
- Make conversion and export temporary files unique, preserve archive
  permissions, and refuse a destination created concurrently.
- Execute archive, mount and file operations with argument arrays rather than
  evaluating paths as shell code.
- Refuse to remove temporary trees or reset zram while any nested mount remains;
  treat an inability to inspect mounts as unsafe.
- Refuse stage paths that resolve outside the extracted tree and never clean
  stage contents while child mounts remain.
- Exit with a signal-specific status after interruption instead of continuing
  execution after emergency cleanup.
- Download to a unique destination-side temporary and refuse to overwrite an
  existing stage, including one created while the download is running.
- Require verified Gentoo signatures on the stage index and DIGESTS, then check
  the SHA-512 or SHA-256 entry from the signed DIGESTS; never accept an
  unavailable or unverifiable checksum.
- Keep shared-cache lock files in place so concurrent processes cannot lock
  different inodes for the same cache.
- Bind each shared cache workspace to its configured root and sidecar; reject
  mismatched sessions or abandoned mounted workspaces rather than mixing or
  deleting cache data. Abort if unpacking fails.
- Reject shared cache workspace paths that overlap stages, lock metadata,
  protected directories, or another shared workspace.
- Surface cache pack, install and unmount failures and retain mounted workspaces
  for recovery; do not change ownership of sidecars not written by this run.
- Check shared-cache locking and holder metadata operations and update holder
  files atomically within the lock directory.
- Do not recursively change stage-local cache permissions when `SKIP_CACHE=1`.
- Return the documented runtime error status when shared-library errors occur.
- Respect `DRY_RUN=1` for note editing and deletion and report editor or
  deletion errors.
- Allocate a private zram device through the kernel hot-add interface instead
  of resetting a device selected by a racy free-device lookup.
- Retain the stage after interruptions or post-chroot errors until the user
  has explicitly discarded changes or successfully saved them.
- Never overwrite or remove a pre-existing sccache sandbox configuration in a
  stage; remove only the temporary configuration created by this run.
- Fall back to the standard `zstd` compressor when `pzstd` is unavailable.
- Validate only settings needed by each command, avoid scanning stages for
  unrelated commands and require `pv` only for operations that use it.
- Allow help and version output when no configuration file is installed.
- Open archives with uppercase extensions consistently with the stage list.
- List notes for stages in subdirectories as well as the stage folder root.
- Preserve stage filenames containing newlines when building the stage list.
- Report note deletion and rename failures, and refuse to overwrite a stage or
  its notes if a rename destination appears concurrently.
- Reject ambiguous stage basenames and resolve numeric indexes as decimal,
  including indexes with leading zeroes.

### Changed

- Display archive extraction and compression progress on separate lines from
  their labels and completion messages.
- Discover Gentoo download profiles from the mirror and prompt for missing
  architecture or profile arguments; retain existing aliases and complete
  published profiles dynamically.
- Initialize FILE cache permissions only when creating the workspace; reject
  concurrent stages with different portage UID/GID instead of repeatedly
  changing ownership beneath running sessions.
- Resolve completion paths through `--print-tarball-folder`, scan stages once,
  preserve filenames with spaces and complete destination extensions.
- Update dependency, conversion and export documentation to match their
  actual command requirements and atomic installation behavior.
- Refresh the CLI output with consistent labels, compact headers, clearer
  diagnostics on stderr, and restrained color that is disabled for redirected
  output or when `NO_COLOR` is set.

### Added

- Add `verify` to check archive compression and tar structure without extracting.
- Add `status` to display stage lock PIDs, shared cache holders and filesystem
  space; newly created stage locks record their process ID.

[3.0.0]: https://github.com/StormBytePP/StormByte-StageManager/compare/2.0.1...3.0.0

## [2.0.1] - 2026-09-16

Restore post-chroot ccache statistics that `use` / `rebase` already invoked.

### Fixed

- `show_ccache_stats` was called after `do_chroot` but never defined
  (`orden no encontrada` on line 1271). Print `ccache -s` from inside the
  stage when `USE_CCACHE=YES` and the stage binary exists.
- Drop the duplicated `show_sccache_stats` definition left next to the
  missing ccache helper.

[2.0.1]: https://github.com/StormBytePP/StormByte-StageManager/releases/tag/2.0.1

## [2.0.0] - 2026-09-01

Codec table, stream convert/export, root only where mounts exist, and a trap
that only tears down what this PID created.

Requires **StormByte-functions-bash ≥ 1.3.0**. Conf keys are unchanged;
`convert` / `export` ignore `STORAGE_SYSTEM` / `STORAGE_SIZE`.

### Added

- Short write extensions: `.tgzip`, `.tbzip2`, `.txz`, `.tzd`. Also read
  `.tzstd`, `.tar.zst`, and the 1.0.0 aliases.
- `format_from_extension` / `canonical_extension` — one table for list, use,
  convert and export.
- Stream recompress: `pv | decompress | compress > dest.partial && mv`.
  Same codec → `cp --reflink=auto` (fallback `cp`). Same path → no-op.
- `use` / `rebase` re-exec `sudo -E` when `euid != 0`. Written stages and
  FILE sidecars packed by this PID are `chown`'d to `SUDO_UID:SUDO_GID`.
- Trap inventory (`_did_lock`, `_did_tmp`, `_did_zram`, `_partial_path`):
  explicit umount of pkg/distfiles/repos/patches/extra and `/proc` `/dev`
  `/sys` `/run`; no `rm -rf` of a live mountpoint; zram reset only if this
  PID allocated the device and the mount is gone.
- `FORCE=1` sets `CONFIRM=1` for `confirm_yes` from `functions.sh`.
- Docs, man and completion for 2.0.0 (export has no format argument).

### Changed

- `STORMBYTE_STAGEMANAGER_VERSION` `1.0.0` → `2.0.0`.
- `REQUIRE_STORMBYTE_FUNCTIONS` `1.2.0` → `1.3.0`.
- `convert <stage> <gzip|bzip2|xz|zstd>` writes the canonical short name
  next to the source. No extract, no tmpfs/zram, no root.
- `export <stage> <dest_folder>` is convert with a fixed name
  `<stem>-YYYYMMDD.txz` and codec xz. Third argument removed.
- `set_and_check_file` sets codec from the extension; it does not call
  `set_compression` (that rewrote the output name and rejected `.tzd`).
- `save_changes` on rebase takes a destination path that need not exist.
- `list` / `notes` / `config` / `convert` / `export` / `delete` / `rename` /
  `download` run as the invoking user.

### Fixed

- `list` showed `.tzd` then `use 0` died with `Unknown format: tzd`.
- Convert/export no longer unpack a multi-gigabyte tree to change codec.
- Ctrl-C no longer `rm -rf`s a tree that failed to unmount.
- Vendored `functions.sh` in the repo is not the source of truth; the
  packaged helper is.

### Removed

- `export` format argument (`export <stage> <dir> <format>`).
- Root requirement on commands that only touch files.

[2.0.0]: https://github.com/StormBytePP/StormByte-StageManager/releases/tag/2.0.0

## [1.0.0] - 2026-08-21

Initial public release of **StormByte-StageManager**: a Bash CLI for managing Gentoo stage tarballs (list, chroot, rebase, convert, export, delete, rename, download, notes), with configurable temporary storage, optional host bind mounts, ccache/sccache support (including shared FILE mode), locking, and idempotent cleanup.

### Added

#### Commands
- **`list`** (`ls`) — list stages under `TARBALL_FOLDER` with index, size, mtime, and `[notes]` / `[lock]` flags
- **`use`** — extract stage, apply binds and optional caches, enter interactive chroot, clean Portage temps, optionally save and recompress
- **`rebase`** — same as `use`, saving to a new filename (compression from the new extension)
- **`convert`** — recompress a stage in place to gzip / bzip2 / xz / zstd
- **`export`** — recompress into an existing destination folder with a dated output name
- **`delete`** (`rm`) — delete a stage (and notes sidecar) with confirmation
- **`rename`** — rename a stage within `TARBALL_FOLDER` (notes sidecar when present)
- **`download`** — fetch official Gentoo stage3 for i486 / i686 / amd64 / x32 and common profiles
- **`notes list`** / **`notes <stage> edit|delete`** — free-form per-stage notes via configured editor
- **`config`** — print resolved paths, storage, cache flags, shared workspace roots, binds, and environment overrides
- **`help`** / **`help <command>`** / **`help compression`** — built-in usage
- **`--version`** / **`-V`** — print program version

#### Stage selection
- Select stages by **zero-based index** or by **filename** (basename under `TARBALL_FOLDER` or absolute path)
- Supported extensions: `tar.gz`, `tgz`, `tar.bz2`, `tbz2`, `tar.xz`, `txz`, `tar.zstd`, `tzd`
- Sidecars `ccache.tbz2` / `sccache.tbz2` excluded from the stage list

#### Storage backends
- **`folder`**, **`tmpfs`**, **`zram`**, or **`auto`** (prefer zram, then tmpfs, then folder)
- Configurable size and optional zram compression algorithm (`zstd`, `lz4`, `lz4hc`)
- Fallback from zram to tmpfs when no free zram device is available

#### Host integration
- Optional bind mounts for PKGDIR, distfiles, Gentoo repos, `/etc/portage/patches`, and `EXTRA_BIND_MOUNT` (semicolon-separated absolute paths; protected roots rejected)
- Path validation for config paths (absolute, no `..`, restricted character set)

#### Compiler caches (ccache / sccache)
- **ccache** and **sccache** via host **BIND** mount or packed sidecars under `TARBALL_FOLDER` (`ccache.tbz2` / `sccache.tbz2`)
- **Shared FILE mode**: expand sidecars into a shared tmpfs workspace (`/tmp/StormByte-ccache`, `/tmp/StormByte-sccache` by default) so concurrent `use` / `rebase` sessions share one hot cache
- Coordination with **`flock`** and a holders list of live PIDs; dead PIDs pruned on acquire/release
- **Last session** to exit packs the workspace back into the sidecar and unmounts the tmpfs
- Sidecar pack is **independent** of stage “Save changes?” — compiler caches persist even when the stage is discarded
- Missing sidecars on first use are allowed (empty workspace, packed on last exit)
- Transparent chroot environment: `CCACHE_DIR`, `FEATURES+=ccache`, `SCCACHE_DIR`, `SCCACHE_CACHE_SIZE`, without writing cache config into the stage tree
- sccache server started on chroot entry and **stopped before unmount** (avoids busy tmpfs)
- `SKIP_CACHE=1` skips shared FILE acquire/pack for a single run
- Optional ccache statistics after leaving the chroot
- Optional overrides: `CCACHE_SHARE_ROOT`, `SCCACHE_SHARE_ROOT`, `CACHE_LOCK_DIR`, `CCACHE_TMPFS_SIZE`, `SCCACHE_TMPFS_SIZE`, `SCCACHE_CACHE_SIZE`

#### Download integrity
- Retries on transient network failures
- Best-effort verification against remote **DIGESTS** (SHA-512 preferred, else SHA-256)
- Validation of stage paths parsed from the info file

#### Safety and operations
- Per-stage lock files under `/tmp/.<basename>.lock`
- Idempotent emergency cleanup on `EXIT` / `INT` / `TERM` / `HUP` (stop sccache, drop stage-side cache binds, last-holder shared-cache pack, unmount, zram reset, partial `.compress` removal, lock removal)
- Interactive confirmations for destructive or overwrite actions; `FORCE=1` to skip where applicable
- `DRY_RUN=1` to simulate heavy or destructive actions
- Progress via **`pv`** (required) on extract, compress, download, and FILE cache pack paths
- Phase timing for extract / compress / download
- Free-space warning before large extract/compress work
- Parallel compressors when present (`pigz`, `lbzip2`, `pxz`, `pzstd`)

#### Environment overrides
- `TARBALL_FOLDER`, `STORAGE_SYSTEM`, `STORAGE_SIZE`, `DRY_RUN`, `FORCE`, `SKIP_CACHE`
- Shared cache roots and sizes as listed under Compiler caches

#### Packaging and docs
- Example configuration (`StormByte-StageManager.conf`) with generic default paths
- Bash completion (commands, aliases `ls`/`rm`, `config`, `notes list`, index and filename selection, download profiles, directory completion for export)
- Manual page (`StormByte-StageManager.1`) documenting shared FILE cache behaviour
- README documenting full CLI behaviour and shared cache lifecycle

### Notes

- This is the first stable public release of the StageManager CLI.
- Requires root for mounts, chroot, and zram operations.
- Requires `bash`, `tar`, `curl`, `find`, `pv`, and `flock`; parallel compressors and `zramctl` are recommended.
- Designed for Gentoo stage3 workflows but works with any matching rootfs tarball layout.

[1.0.0]: https://github.com/StormBytePP/StormByte-StageManager/releases/tag/1.0.0