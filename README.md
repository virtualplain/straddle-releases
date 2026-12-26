# [![Straddle — One cell. Separate machines.](.github/assets/straddle-banner.svg)](https://virtualplain.cc/straddle/)

Straddle runs your coding agent in an isolated Linux microVM on your Mac. You review its commits before merging. This repository holds the downloads.

By [Virtual Plain](https://github.com/virtualplain) · In development · Works with Claude Code today

## Install

You’ll need [Homebrew](https://brew.sh/) on a Mac with Apple silicon and macOS 15 or later. There is no Intel or Linux build.

```sh
brew install virtualplain/tap/straddle
```

Then open a Git project:

```sh
cd ~/code/shop
straddle go
```

**Claude runs commands without asking by default.** Check [what you grant it](https://virtualplain.cc/straddle/docs/) before you start.

To update, stop your microVMs, then run `straddle daemon stop` and `brew upgrade straddle`.

## What a release contains

Each version on the [releases page](https://github.com/virtualplain/straddle-releases/releases) has these files.

| File | Contents |
| --- | --- |
| `straddle-VERSION-macos-arm64.tar.gz` | Straddle and the guest files it needs |
| `SHA256SUMS` | Checksums for the files in the release |
| `manifest.json` | Guest version and file hashes |
| `LICENSE` | Apache 2.0 licence for Straddle |
| `NOTICES.txt` | Licences and attributions for third-party software |
| `SOURCES` | Third-party components and the address of their source archive |
| `build-scripts.tar.gz` | Scripts used to assemble the third-party parts |
| `sbom.cdx.json` | Dependency inventory in CycloneDX format |

Releases tagged `sources-*` hold the third-party source archives. You don’t need them to run Straddle.

## Check a download

Put the archive and `SHA256SUMS` in the same directory, then run:

```sh
shasum -a 256 --ignore-missing -c SHA256SUMS
```

You should see the archive name followed by `OK`. This detects a damaged file. The programs are signed ad hoc and are not notarised by Apple, so the signature doesn’t identify the publisher.

## Get help

Read the [documentation](https://virtualplain.cc/straddle/docs/) or [report an issue](https://github.com/virtualplain/straddle-releases/issues). Include your macOS version, your Straddle version, the command you ran and the error message. Remove credentials and private project details first.

## Licence

The Straddle local runtime is licensed under [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0). Third-party parts keep their own licences, listed in `NOTICES.txt`. The Apache licence does not cover the Virtual Plain and Straddle names or brand artwork.
