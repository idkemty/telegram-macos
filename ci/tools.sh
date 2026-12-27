#!/bin/bash
# Installs what README.md of TelegramHost, the engine and the call library name:
# Swift from swift.org with its signature checked, Rust and Git of the runner,
# apt packages of Ubuntu, GNU Make from its source at gnu.org, NASM from nasm.us, Meson and Ninja from PyPI.
# "tools.sh run" installs only what the finished app needs on Linux.
set -euo pipefail
swift=6.4.4
site="https://download.swift.org/swift-$swift-release"

if [ "$RUNNER_OS" = Linux ]; then
    packages="libasound2-dev libpulse-dev libpipewire-0.3-dev libglib2.0-dev libgbm-dev libdrm-dev libegl-dev libgl-dev zlib1g-dev
        libx11-dev libxcomposite-dev libxdamage-dev libxext-dev libxfixes-dev libxrandr-dev libxtst-dev
        libfontconfig-dev libfreetype-dev libxkbcommon-dev libxkbcommon-x11-dev libxcb1-dev libwebkit2gtk-4.1-dev libcurl4-openssl-dev libxml2-dev"
    if [ "${1:-}" = run ]; then packages="$packages mesa-vulkan-drivers xvfb openbox xdotool imagemagick x11-utils dbus python3-dbus python3-gi fonts-dejavu-core fonts-noto-color-emoji"
    else packages="$packages clang-18 lld-18 llvm-18 cmake ninja-build meson nasm gperf make perl pkg-config gcc"; fi
    sudo apt-get update -q
    sudo apt-get install -y -q --no-install-recommends $packages > /dev/null
    [ "${1:-}" = run ] && exit 0
    # Room on the disk: these belong to other kinds of projects.
    sudo rm -rf /usr/local/lib/android /usr/share/dotnet /opt/ghc /usr/local/.ghcup /opt/hostedtoolcache/CodeQL
    name="swift-$swift-RELEASE-ubuntu24.04"
    cd "$RUNNER_TEMP"
    curl -fsSL --retry 5 -O "$site/ubuntu2404/swift-$swift-RELEASE/$name.tar.gz" -O "$site/ubuntu2404/swift-$swift-RELEASE/$name.tar.gz.sig"
    for address in https://www.swift.org/keys/all-keys.asc https://swift.org/keys/all-keys.asc; do
        curl -fsSL --compressed --retry 5 -o keys.asc "$address"; head -c 60 keys.asc | head -1
        gpg --import keys.asc && break
    done
    gpg --verify "$name.tar.gz.sig" "$name.tar.gz"
    mkdir swift && tar xzf "$name.tar.gz" -C swift --strip-components=1 && rm "$name.tar.gz"
    echo "$RUNNER_TEMP/swift/usr/bin" >> "$GITHUB_PATH"
    export PATH="$RUNNER_TEMP/swift/usr/bin:$PATH"
else
    cd "$RUNNER_TEMP"
    curl -fsSL --retry 5 -o swift.exe "$site/windows10/swift-$swift-RELEASE/swift-$swift-RELEASE-windows10.exe"
    # The toolchain without assertions, as tools/engine/README.md says.
    powershell -NoProfile -Command '
        $ErrorActionPreference = "Stop"
        $s = Get-AuthenticodeSignature swift.exe
        if ($s.Status -ne "Valid") { throw "The signature of the Swift installer is $($s.Status)" }
        "Signed by $($s.SignerCertificate.Subject)"
        $p = Start-Process -Wait -PassThru ./swift.exe -ArgumentList "/quiet","/norestart","OptionsInstallAssertsToolchain=0","OptionsInstallNoAssertsToolchain=1"
        if ($p.ExitCode -notin 0,3010) { throw "The Swift installer ended with $($p.ExitCode)" }
        $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "User"); if (!$sdk) { $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "Machine") }
        [IO.File]::WriteAllText("$pwd/sdk", $sdk)'
    echo "SDKROOT=$(cat sdk)" | tee -a "$GITHUB_ENV"
    rm swift.exe
    home="$(cygpath "$LOCALAPPDATA")/Programs/Swift"
    for folder in "$home"/Toolchains/*/usr/bin "$home"/Runtimes/*/usr/bin; do
        ls -d "$folder"; cygpath -w "$folder" >> "$GITHUB_PATH"; export PATH="$folder:$PATH"
    done
    # GNU Make is built from its source, because the 4.2.1 in the Perl of the runner crashes on libvpx. NASM comes from nasm.us.
    mkdir -p /d/tools
    curl -fsSL --retry 5 -O https://ftp.gnu.org/gnu/make/make-4.4.1.tar.gz
    echo "dd16fb1d67bfab79a72f5e8390735c49e3e8e70b4945a15ab1f81ddb78658fb3  make-4.4.1.tar.gz" | sha256sum -c
    tar xzf make-4.4.1.tar.gz
    (cd make-4.4.1 && cmd //c "build_w32.bat --without-guile" > ../make.log 2>&1) || { tail -30 make.log; exit 1; }
    cp make-4.4.1/WinRel/gnumake.exe /d/tools/make.exe
    curl -fsSL --retry 5 -o nasm.zip https://www.nasm.us/pub/nasm/releasebuilds/2.16.03/win64/nasm-2.16.03-win64.zip
    echo "3ee4782247bcb874378d02f7eab4e294a84d3d15f3f6ee2de2f47a46aa7226e6  nasm.zip" | sha256sum -c
    python -m zipfile -e nasm.zip nasm && cp nasm/*/nasm.exe /d/tools/
    echo 'D:\tools' >> "$GITHUB_PATH"; export PATH="/d/tools:$PATH"
    python -m pip install -q meson ninja
    make --version | head -1; nasm --version
    # The build of the call library would pick these up.
    for file in $(type -ap ccache sccache | sort -u); do mv "$file" "$file.aside" 2>/dev/null || mv "$file.exe" "$file.exe.aside"; done
fi

swift --version
cargo --version
if ! command -v plutil; then
    found="$(find "$(dirname "$(command -v swift)")" -maxdepth 1 -iname 'plutil*' | head -1)"
    echo "plutil beside swift: ${found:-none}"
    [ -n "$found" ]
fi
