#!/bin/bash
# Swift from swift.org with its signature checked, and the packages the workflow of Loom names for LoomDesktop.
set -euo pipefail
swift=6.4.4 name=swift-6.4.4-RELEASE-ubuntu24.04
sudo apt-get update -q
sudo apt-get install -y -q --no-install-recommends libasound2-dev libfontconfig-dev libwayland-dev libx11-xcb-dev libxcb-randr0-dev libxcb-xfixes0-dev libxkbcommon-dev libxkbcommon-x11-dev \
    mesa-vulkan-drivers pkg-config xvfb fonts-dejavu-core fonts-noto-color-emoji > /dev/null
sudo rm -rf /usr/local/lib/android /usr/share/dotnet /opt/ghc /usr/local/.ghcup /opt/hostedtoolcache/CodeQL
cd "$RUNNER_TEMP"
site="https://download.swift.org/swift-$swift-release/ubuntu2404/swift-$swift-RELEASE"
curl -fsSL --retry 5 -O "$site/$name.tar.gz" -O "$site/$name.tar.gz.sig"
curl -fsSL --compressed --retry 5 -o keys.asc https://www.swift.org/keys/all-keys.asc
gpg -q --import keys.asc
gpg --verify "$name.tar.gz.sig" "$name.tar.gz"
mkdir swift && tar xzf "$name.tar.gz" -C swift --strip-components=1 && rm "$name.tar.gz"
echo "$RUNNER_TEMP/swift/usr/bin" >> "$GITHUB_PATH"
swift/usr/bin/swift --version; cargo --version
