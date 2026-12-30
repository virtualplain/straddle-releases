#!/bin/sh
# Install or upgrade Straddle without Homebrew.
#
# Examples:
#   curl -fsSL https://virtualplain.cc/straddle/install.sh | sh
#   curl -fsSL https://virtualplain.cc/straddle/install.sh | STRADDLE_TRACK=pre-release sh
#   curl -fsSL https://virtualplain.cc/straddle/install.sh | STRADDLE_VERSION=v0.4.0 sh
#
# Environment variables:
#   STRADDLE_TRACK     "stable" (the default), or "pre-release" for the newest version of any kind
#   STRADDLE_VERSION   install this version
#
# It puts the programs in /opt/straddle and a link in /usr/local/bin. Root owns both, so it asks for sudo.
# It does not change ~/.straddle, which holds your microVMs and settings.
set -eu

# The website holds the version of each track, and sends each download to the place that stores it.
SITE=https://virtualplain.cc/straddle
SCRIPT=$SITE/install.sh
# The path must stay the same at each upgrade: the AppArmor profile of Ubuntu names it.
DIRECTORY=/opt/straddle
LINK=/usr/local/bin/straddle

say() { printf '%s\n' "$*"; }
fail() {
	printf 'install.sh: %s\n' "$*" >&2
	exit 1
}
has() { command -v "$1" >/dev/null 2>&1; }

# older VERSION MINIMUM compares the first two numbers.
older() {
	awk -v a="$1" -v b="$2" 'BEGIN { split(a, x, "."); split(b, y, "."); exit !(x[1]+0 < y[1]+0 || (x[1]+0 == y[1]+0 && x[2]+0 < y[2]+0)) }'
}

as_root() {
	if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

# find_platform sets platform, and stops on a computer that cannot run Straddle.
find_platform() {
	machine=$(uname -m)
	case $(uname -s) in
	Darwin)
		# A shell under Rosetta says x86_64 on Apple silicon.
		if [ "$machine" != arm64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ]; then
			fail 'Straddle needs a Mac with Apple silicon. There is no Intel build.'
		fi
		version=$(sw_vers -productVersion)
		if older "$version" 15.0; then fail "Straddle needs macOS 15 or later. This is macOS $version."; fi
		platform=macos-arm64
		;;
	Linux)
		case $machine in
		aarch64 | arm64) platform=linux-arm64 ;;
		x86_64 | amd64) platform=linux-amd64 ;;
		*) fail "Straddle for Linux needs an arm64 or x86_64 processor. This is $machine, and there is no build for it." ;;
		esac
		version=$(uname -r)
		if older "$version" 6.1; then fail "Straddle needs Linux 6.1 or later. This is Linux $version."; fi
		glibc=$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{ print $2 }') || glibc=
		[ -n "$glibc" ] || fail 'Straddle needs glibc. This system has another C library, such as musl.'
		if older "$glibc" 2.34; then fail "Straddle needs glibc 2.34 or later. This is glibc $glibc."; fi
		;;
	*) fail "Straddle runs on macOS and Linux. This is $(uname -s)." ;;
	esac
}

# find_tag sets tag, from the user or from the file of the track on the website.
find_tag() {
	if [ -n "$wanted" ]; then
		tag=v${wanted#v}
	else
		tag=$(curl -fsSL --retry 3 "$SITE/releases/$track.txt") || fail "cannot read the $track version from $SITE."
	fi
	printf '%s\n' "$tag" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$' || fail "this is not a version of Straddle: $tag"
}

# check_other_install stops if another copy of Straddle comes first or uses the name of the link.
check_other_install() {
	if [ -e "$LINK" ] || [ -L "$LINK" ]; then
		[ "$(readlink "$LINK" || true)" = "$DIRECTORY/straddle" ] || fail "$LINK is not from this script. Remove it first."
	fi
	if [ -e "$DIRECTORY" ] && [ ! -f "$DIRECTORY/straddled" ]; then
		fail "$DIRECTORY exists, and it does not hold Straddle. Move it first."
	fi
	other=$(command -v straddle || true)
	case $other in
	'' | "$LINK" | "$DIRECTORY"/*) ;;
	*)
		if has brew && brew list --formula straddle >/dev/null 2>&1; then
			fail 'Homebrew already installed Straddle. To upgrade it, run: brew upgrade straddle
To use this script instead, stop your microVMs, and run: straddle daemon stop && brew uninstall straddle'
		fi
		fail "there is another Straddle at $other. Remove it first."
		;;
	esac
}

download() {
	name=straddle-$tag-$platform
	from=$SITE/download/$tag
	curl -fsSL --retry 3 -o "$work/SHA256SUMS" "$from/SHA256SUMS" || fail "cannot download $tag. Is it on $SITE/docs/releases/?"
	expected=$(awk -v file="$name.tar.gz" '$2 == file { print $1 }' "$work/SHA256SUMS")
	if [ -z "$expected" ]; then
		if [ -n "$wanted" ] || [ "$track" != stable ]; then fail "$tag has no package for $platform."; fi
		fail "$tag, the latest release, has no package for $platform. To install a pre-release, run:
  curl -fsSL $SCRIPT | STRADDLE_TRACK=pre-release sh"
	fi
	say "Downloading Straddle $tag for $platform"
	if [ -t 2 ]; then progress=--progress-bar; else progress=-sS; fi
	curl -fL "$progress" --retry 3 -o "$work/package.tar.gz" "$from/$name.tar.gz" || fail 'the download failed. Nothing changed.'
	if has sha256sum; then
		actual=$(sha256sum "$work/package.tar.gz")
	else
		actual=$(shasum -a 256 "$work/package.tar.gz")
	fi
	[ "${actual%% *}" = "$expected" ] || fail 'the download is damaged: its SHA-256 is wrong. Nothing changed.'
}

# restore_old puts the old version back if an upgrade stopped between its two moves.
restore_old() {
	if [ ! -e "$DIRECTORY" ] && [ -f "$DIRECTORY.old/straddled" ]; then
		as_root mv "$DIRECTORY.old" "$DIRECTORY" || fail "cannot put the old version back. Run: sudo mv $DIRECTORY.old $DIRECTORY"
		say 'The old version of Straddle is back.' >&2
	fi
}

# clean_up runs at each end of the script. A second Ctrl+C does not stop it.
clean_up() {
	trap '' HUP INT TERM
	restore_old
	rm -rf "$work"
	if [ -e "$DIRECTORY.new" ]; then as_root rm -rf "$DIRECTORY.new"; fi
}

install_files() {
	[ "$(id -u)" -eq 0 ] || say "Installing in $DIRECTORY with sudo"
	# An earlier run that was killed can leave the only copy in .old.
	restore_old
	# Unpack and test the new version beside the old one, while the old daemon still runs.
	as_root rm -rf "$DIRECTORY.new" "$DIRECTORY.old"
	as_root mkdir -p "$DIRECTORY.new" "${LINK%/*}"
	as_root tar -xzf "$work/package.tar.gz" -C "$DIRECTORY.new" --strip-components 1 --no-same-owner
	as_root chown -R 0:0 "$DIRECTORY.new"
	as_root chmod -R u+w,go-w,a+rX "$DIRECTORY.new"
	if [ ! -x "$DIRECTORY.new/straddle" ] || [ ! -x "$DIRECTORY.new/straddled" ]; then fail 'the package is not complete. Nothing changed.'; fi
	"$DIRECTORY.new/straddle" --help >/dev/null || fail 'the new version does not run on this computer. Nothing changed.'
	# An upgrade must not change the programs of a daemon that runs. The command refuses while microVMs run.
	if [ -x "$DIRECTORY/straddle" ]; then
		"$DIRECTORY/straddle" daemon stop || fail 'the daemon of the old version still runs. Stop your microVMs, and run this again. Nothing changed.'
	fi
	# If this stops before the second move, clean_up puts the old version back.
	if [ -e "$DIRECTORY" ]; then as_root mv "$DIRECTORY" "$DIRECTORY.old"; fi
	as_root mv "$DIRECTORY.new" "$DIRECTORY"
	as_root ln -sfn "$DIRECTORY/straddle" "$LINK"
	as_root rm -rf "$DIRECTORY.old"
}

todo() {
	todos="$todos
- $*"
}

# prepare_linux sets up the sandbox, and says what the user must still do.
prepare_linux() {
	if ! "$DIRECTORY/straddle" setup sandbox >/dev/null 2>&1; then
		say 'Setting up the sandbox. Ubuntu needs an AppArmor profile for it.'
		as_root "$DIRECTORY/straddle" setup sandbox || todo 'The sandbox does not work yet. Run: straddle setup sandbox'
	fi
	if [ ! -e /dev/kvm ]; then
		todo 'There is no /dev/kvm. Turn on virtualization. A virtual machine needs nested virtualization.'
	elif [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
		todo "You cannot use /dev/kvm yet. Run this, and then log in again: sudo usermod -aG $(stat -c %G /dev/kvm) $(id -un)"
	fi
	if ! has git; then
		todo 'Install Git. Straddle does not start without it.'
	elif older "$(git --version | awk '{ print $3 }')" 2.47; then
		todo 'Your Git is older than 2.47. Straddle works, but a microVM cannot push to GitHub over HTTPS.'
	fi
}

main() {
	track=${STRADDLE_TRACK:-stable}
	wanted=${STRADDLE_VERSION:-}
	case $track in
	stable | pre-release) ;;
	*) fail "STRADDLE_TRACK is stable or pre-release, not $track" ;;
	esac
	# With sudo, this script would look for the daemon of root and not for yours.
	if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then fail 'run this without sudo. It asks for sudo when it needs it.'; fi
	for tool in curl tar awk; do has "$tool" || fail "this script needs $tool."; done
	[ "$(id -u)" -eq 0 ] || has sudo || fail 'this script needs sudo.'

	find_platform
	check_other_install
	find_tag
	work=$(mktemp -d)
	trap clean_up EXIT
	trap 'exit 1' HUP INT TERM
	download
	install_files
	todos=
	[ "$platform" = macos-arm64 ] || prepare_linux
	case :$PATH: in
	*":${LINK%/*}:"*) ;;
	*) todo "Add ${LINK%/*} to your PATH." ;;
	esac

	say "Straddle $tag is installed."
	[ -z "$todos" ] || say "
Before you start:$todos"
	say '
Open a Git project, and run: straddle go'
}

# The last line starts the script, so a download that stops early runs nothing.
main
