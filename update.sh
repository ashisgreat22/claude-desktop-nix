#!/usr/bin/env bash
# Updates sources.json to the newest claude-desktop in Anthropic's apt repository.
# Verifies the repository's signed Release file, then the Packages indexes against it.
# Needs: curl, gawk, gnupg, jq, nix.
set -euo pipefail

repo=https://downloads.claude.ai/claude-desktop
suite=$repo/apt/stable/dists/stable
fingerprint=31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE
declare -A debian_arch=([x86_64-linux]=amd64 [aarch64-linux]=arm64)

cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export GNUPGHOME=$work/gnupg
mkdir -m 700 "$GNUPGHOME"

curl -fsSL "$repo/key.asc" -o "$work/key.asc"
gpg --batch --quiet --import "$work/key.asc"
gpg --batch --list-keys --with-colons | grep -q "^fpr:::::::::$fingerprint:" ||
  { echo "signing key is not $fingerprint" >&2; exit 1; }

curl -fsSL "$suite/Release" -o "$work/Release"
curl -fsSL "$suite/Release.gpg" -o "$work/Release.gpg"
gpg --batch --status-fd 1 --verify "$work/Release.gpg" "$work/Release" 2>/dev/null |
  grep -q "^\[GNUPG:\] VALIDSIG $fingerprint " ||
  { echo "Release signature is not valid for $fingerprint" >&2; exit 1; }

# Prints "version path sha256-hex" of the newest package in a verified Packages index.
latest_package() {
  local arch=$1 index=main/binary-$1/Packages
  curl -fsSL "$suite/$index" -o "$work/Packages.$arch"
  local expected actual
  expected=$(awk -v f="$index" '$3 == f && length($1) == 64 { print $1; exit }' "$work/Release")
  actual=$(sha256sum "$work/Packages.$arch" | cut -d' ' -f1)
  [[ $expected == "$actual" ]] || { echo "$index does not match Release" >&2; exit 1; }
  awk -v RS= -F'\n' '
    {
      for (i = 1; i <= NF; i++) {
        split($i, kv, ": ")
        if (kv[1] == "Version") version = kv[2]
        if (kv[1] == "Filename") path = kv[2]
        if (kv[1] == "SHA256") hash = kv[2]
      }
      print version, path, hash
    }' "$work/Packages.$arch" | sort -V | tail -n 1
}

sources='{}'
version=
for system in "${!debian_arch[@]}"; do
  read -r arch_version path hex < <(latest_package "${debian_arch[$system]}")
  [[ -z $version || $version == "$arch_version" ]] ||
    { echo "$system is at $arch_version but others are at $version" >&2; exit 1; }
  version=$arch_version
  hash=$(nix hash convert --hash-algo sha256 --from base16 --to sri "$hex")
  sources=$(jq --arg s "$system" --arg p "$path" --arg h "$hash" \
    '.[$s] = {path: $p, hash: $h}' <<<"$sources")
done

jq -S --arg v "$version" '{version: $v} + .' <<<"$sources" >sources.json
echo "claude-desktop $version"
