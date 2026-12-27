# SpaceSweep

[![ARM64 builds](https://github.com/Dhiva-Labs/SpaceSweep/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Dhiva-Labs/SpaceSweep/actions/workflows/ci.yml)
![Linux x64 | arm64](https://img.shields.io/badge/Linux-x64%20%7C%20arm64-informational?logo=linux&logoColor=white)
![Android](https://img.shields.io/badge/Android-8.0%2B-informational?logo=android&logoColor=white)
![Linux: tarball | rpm | Arch | AppImage | Flatpak](https://img.shields.io/badge/Linux-tarball%20%7C%20rpm%20%7C%20Arch%20%7C%20AppImage%20%7C%20Flatpak-informational?logo=linux&logoColor=white)

**Free up space on your Android phone or Linux desktop.** Find duplicate files, clear app caches,
sweep away junk and spot the files eating your storage — all on-device, no ads,
no tracking, no network access.

**Documentation:** step-by-step guides at [learn.dhivalabs.com](https://learn.dhivalabs.com/apps/spacesweep/): [install](https://learn.dhivalabs.com/apps/spacesweep/install) · [beginner guide](https://learn.dhivalabs.com/apps/spacesweep/getting-started) · [troubleshooting](https://learn.dhivalabs.com/apps/spacesweep/faq). New to the topic? Try the [Android and ADB](https://learn.dhivalabs.com/tracks/android/) learning track.

<p>
  <img src="docs/screenshots/home.png" width="180" alt="Home, dark">
  <img src="docs/screenshots/home-light.png" width="180" alt="Home, light">
  <img src="docs/screenshots/duplicates.png" width="180" alt="Duplicate files">
</p>
<p>
  <img src="docs/screenshots/app-cache.png" width="180" alt="App cache">
  <img src="docs/screenshots/junk.png" width="180" alt="Junk files">
  <img src="docs/screenshots/large-files.png" width="180" alt="Large files">
</p>

The home screen's storage ring splits used space into photos, videos, apps
and everything else (with usage access). The look is "Lilac night": ink-black
and lavender surfaces with lilac, pink, lime and peach accents, set in
[Space Grotesk](https://github.com/floriankarsten/space-grotesk) (SIL OFL 1.1,
bundled in `assets/fonts`, so the app still needs no internet access).

## Features

### Duplicate files
- Compares **file content**, not names: files are grouped by size, then by a
  SHA-256 of three 16 KB samples (start, middle, end), and only the remaining
  candidates are hashed in full. Most files are never read completely.
- Groups are sorted by how much space they'd free, with image thumbnails and
  filters for images, videos, audio, documents and archives.
- Nothing is ticked for you. Tick copies yourself, or use the menu to select
  all but the oldest, the newest or the shortest path. The last copy can't be
  ticked.
- Ignores files below a size you choose (1 KB – 1 MB) and, unless you opt in,
  hidden folders.

### App cache
- Lists every app by cache size (system apps optional), with icons.
- **Trim caches** — asks Android to delete cached files across *all* apps in
  one tap (`StorageManager.allocateBytes`). Android clears the largest caches
  first and may leave small ones alone.
- **Clear app cache folders** (Android 11+) — Android's own confirmation dialog
  that empties every app's cache folder in shared storage
  (`ACTION_CLEAR_APP_CACHE`).
- **Per-app Clear** — opens the app's settings page; when you come back,
  SpaceSweep shows how much you freed.

### Junk files
| Category | What |
|---|---|
| Thumbnail caches | `.thumbnails` folders galleries rebuild on demand |
| Installer files | `.apk/.apks/.xapk/.apkm`, with app name and version |
| Temporary & log files | `.tmp`, `.part`, `.crdownload`, `~$` lock files, `.log` — **older than a day** |
| Files in the trash | `.trashed-*` files waiting in the system trash, also those SpaceSweep moved there |
| Empty folders | folders with nothing inside |

Nothing is ticked for you here either.

### Large files
The biggest files over 10 / 50 / 100 / 500 MB, filterable by type.

## Linux edition

The same app runs on the Linux desktop (x86-64 and ARM64):

<p>
  <img src="docs/screenshots/linux-home.png" width="235" alt="Linux home">
  <img src="docs/screenshots/linux-cache.png" width="235" alt="Linux cache and trash">
</p>

- Duplicate, junk and large-file scans cover your Desktop, Documents,
  Downloads, Music, Pictures and Videos folders (localised names come from
  `~/.config/user-dirs.dirs`). The rest of your home folder, including
  source trees, SDKs and app data, is never scanned.
- **Cache & trash** replaces the Android cache screen: every folder in
  `~/.cache` by size, cleared one at a time or all at once (contents only),
  plus emptying the desktop trash.

Download the tarball for your machine from the
[Releases](https://github.com/Dhiva-Labs/SpaceSweep/releases) page,
`SpaceSweep-<version>-linux-x64.tar.gz` (x86-64) or
`SpaceSweep-<version>-linux-arm64.tar.gz` (ARM64 / aarch64), extract it and run
`./space_sweep`. It needs the GTK 3 runtime (`libgtk-3-0`).

From the next release on, the Releases page also carries packages for other
distributions, for x86-64 (`x86_64`) and ARM64 (`aarch64`), all made from the
same build as the tarball. CI installs each one on its distribution and
starts the app there.

| Distribution | Install |
|---|---|
| Fedora, RHEL/Rocky/Alma | `sudo dnf install ./spacesweep-<version>-1.x86_64.rpm` |
| openSUSE Tumbleweed | `sudo zypper install --allow-unsigned-rpm ./spacesweep-<version>-1.x86_64.rpm` |
| Arch, Manjaro, EndeavourOS | `sudo pacman -U ./spacesweep-<version>-1-x86_64.pkg.tar.zst` |
| Any distribution (AppImage) | `chmod +x SpaceSweep-<version>-x86_64.AppImage && ./SpaceSweep-<version>-x86_64.AppImage` |
| Any distribution (Flatpak) | `flatpak install --user ./spacesweep-<version>-x86_64.flatpak` |

- The `.rpm` is not signed, hence `--allow-unsigned-rpm` on openSUSE. It asks
  for the glibc its files use, so dnf and zypper refuse a system that is too
  old.
- The AppImage needs GTK 3 and glibc 2.34 or newer from the system (Fedora
  35+, RHEL 9, openSUSE Tumbleweed, current Arch).
- The Flatpak needs the GNOME runtime from Flathub
  (`flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo`)
  and has access to your home folder, which it scans and cleans.
- An AUR recipe (`spacesweep-bin`, PKGBUILD + .SRCINFO built from the release
  tarball) is attached as `spacesweep-bin-<version>-aur.tar.gz`; it is not on
  the AUR yet.

## About clearing other apps' caches

Since Android 6, only system apps may wipe another app's internal cache
directly (`CLEAR_APP_CACHE` is a signature permission). "Cleaner" apps that
claim one-tap total cache clearing either drive Settings through accessibility
automation or don't actually clear anything. SpaceSweep uses only the supported
routes above. Verified on an Android 17 emulator: Trim removed a 400 MB cache
planted in another app, and the per-app flow measured 163 MB freed from Gboard.

## Safety

Deleted files go to the trash, with an **Undo** right after:

- On Android 11 and newer, that is Android's own trash, which deletes them
  after 30 days. Until then they still take up space; delete them under Junk
  files, "Files in the trash", to free it sooner.
- On Linux, it is the desktop trash your file manager shows.
- Android 10 and older have no trash. There, deleting is final, and the app
  says so before you confirm.
- Thumbnail caches, which apps rebuild, and files already in the trash are
  deleted at once.

Every delete is re-checked at the moment it happens:

- A duplicate group always keeps at least one copy, and nothing in the group
  is deleted unless that kept copy is still on disk unchanged.
- Any file whose size or modification time changed since the scan — or that
  became a symlink — is skipped, not deleted.
- Nothing outside shared storage, or inside `Android/data` / `Android/obb`, is
  ever touched. Symlinks are never followed.
- "Empty" folders are re-checked for content right before removal; standard
  folders (`DCIM`, `Download`, `Music`, …), hidden folders and the `Android`
  tree are never reported as empty.
- With a filter active, Delete only acts on what's on screen.
- Deleted media is removed from the media store so galleries don't show ghosts.

## Permissions

| Permission | Why |
|---|---|
| `MANAGE_EXTERNAL_STORAGE` (Android 11+) / storage (Android 8–10) | Scan and delete files in shared storage |
| `PACKAGE_USAGE_STATS` (usage access) | Read other apps' cache sizes |
| `QUERY_ALL_PACKAGES` | List installed apps on the cache screen and match APKs to installed apps |

No internet permission. Google Play restricts all-files access and
`QUERY_ALL_PACKAGES` to approved use cases, so a Play release would need a
permissions declaration.

## Building

Requires Flutter 3.44+, plus the Android SDK for Android builds. Runs on Android 8.0 (API 26) or newer, and on Linux (x86-64 and ARM64).

```bash
flutter test                 # unit + widget tests
flutter build apk --release
flutter build linux --release
packaging/build_tarball.sh   # -> dist/SpaceSweep-<version>-linux-<x64|arm64>.tar.gz
```

Flutter cannot cross-compile the Linux desktop target: the bundle lands in
`build/linux/x64/release/bundle` on an x86-64 machine and in
`build/linux/arm64/release/bundle` on an ARM64 one, and `build_tarball.sh`
packs the one for the machine it runs on.

Release builds are signed with the key referenced by `android/key.properties`
(gitignored, like the keystore it points at). Without that file they fall back
to the debug key and Gradle prints a warning.

Official APKs are signed with this certificate:

```
SHA-256: fa:00:f4:e9:2f:1a:07:74:42:a6:67:5a:b8:26:ad:0c:48:c9:ac:72:8c:ec:7c:c2:5b:8f:05:87:3e:11:ce:cd
```

Check a download with `apksigner verify --print-certs SpaceSweep-*.apk`.

Code layout:

```
lib/src/scan/      walker, duplicate finder, junk & large-file scanners, isolate runner
lib/src/clean/     Cleaner: re-checked, guarded deletion
lib/src/platform/  StorageBridge (method channel "space_sweep/storage")
lib/src/ui/        screens
android/.../StorageChannel.kt   StorageStatsManager, allocateBytes, ACTION_CLEAR_APP_CACHE, APK info
```

Scans run on a background isolate and can be cancelled.

## Sponsors

Dhiva Labs is an independent, self-funded lab. [Sponsorships](https://github.com/sponsors/Dhiva-Labs) help bring this project and the rest of Dhiva Labs to every platform, iPhone and Mac included.

[![Sponsor Dhiva Labs](https://img.shields.io/badge/Sponsor-Dhiva%20Labs-ea4aaa?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/Dhiva-Labs)

Monthly sponsors at $10 and up are listed here:

<!-- sponsors -->
*Be the first: [sponsor Dhiva Labs](https://github.com/sponsors/Dhiva-Labs).*
<!-- sponsors -->
