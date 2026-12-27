#!/bin/bash
# Whether SwiftPM can read the packages of commits of loom: before 83dd0ecd6, that one, and today's. Nothing is built.
set -uo pipefail
swift=6.4.4
cd "$RUNNER_TEMP"
curl -fsSL --retry 5 -o swift.exe "https://download.swift.org/swift-$swift-release/windows10/swift-$swift-RELEASE/swift-$swift-RELEASE-windows10.exe"
powershell -NoProfile -Command '
    $ErrorActionPreference = "Stop"
    $s = Get-AuthenticodeSignature swift.exe
    if ($s.Status -ne "Valid") { throw "The signature of the Swift installer is $($s.Status)" }
    $p = Start-Process -Wait -PassThru ./swift.exe -ArgumentList "/quiet","/norestart","OptionsInstallAssertsToolchain=0","OptionsInstallNoAssertsToolchain=1"
    if ($p.ExitCode -notin 0,3010) { throw "The Swift installer ended with $($p.ExitCode)" }
    $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "User"); if (!$sdk) { $sdk = [Environment]::GetEnvironmentVariable("SDKROOT", "Machine") }
    [IO.File]::WriteAllText("$pwd/sdk", $sdk)' || exit 1
export SDKROOT="$(cat sdk)"
home="$(cygpath "$LOCALAPPDATA")/Programs/Swift"
for folder in "$home"/Toolchains/*/usr/bin "$home"/Runtimes/*/usr/bin; do export PATH="$folder:$PATH"; done
swift --version || exit 1

git init -q /d/t && cd /d/t && git remote add origin https://github.com/TelegramMessenger/telegram-macos
for sha in eb8d4f1d738896a05a8f567a2956cd2494572e19 83dd0ecd6d4d21f105f88aa4f98d2d1c79ab909e loom; do
    git fetch -q --depth 1 origin "$sha" && git checkout -q -f FETCH_HEAD && git submodule update -q --init --depth 1 -- packages/Loom || { echo "== $sha couldn't be fetched"; continue; }
    echo "== $sha: $(git log -1 --format='%h %s')"
    grep -n TelegramRust packages/DocumentXPC/Package.swift
    swift package --package-path packages/DocumentXPC show-dependencies --format flatlist > "$RUNNER_TEMP/log" 2>&1; echo "DocumentXPC: exit $?"; grep -a 'error' "$RUNNER_TEMP/log" | cut -c1-400 | sort -u | head -5
done
