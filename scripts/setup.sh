#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Project-local setup for x86-64 Ubuntu 22.04 / WSL. No root or shell profile edits.
set -euo pipefail

usage() {
    cat <<'HELP'
Usage: scripts/setup.sh [--rtl-only] [--check]
  default      Prepare Icarus, Verilator, RISC-V GCC/binutils and Spike.
  --rtl-only   Prepare just the RTL simulation tools.
  --check      Check the selected tools without downloading or writing anything.
Source the printed env.sh path in each new shell before running make.
Overrides: RV32_TOOLS_DIR, OSS_CAD_SUITE, ORFS_ROOT, NANGATE45_DIR,
           BENCHMARK_ROOT, UBUNTU_MIRROR, JOBS. OpenROAD is optional.
Downloads use curl and respect https_proxy.
HELP
}
fail() { printf 'setup: %s\n' "$*" >&2; exit 1; }
rtl_only=0
check=0
for arg in "$@"; do
    case "$arg" in
        --rtl-only) rtl_only=1 ;;
        --check) check=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; fail "Unknown option: $arg" ;;
    esac
done

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
root=$(realpath -m "${RV32_TOOLS_DIR:-$repo/../.tools}")
cache="$root/downloads"
local_bin="$root/local/usr/bin"
suite=$(realpath -m "${OSS_CAD_SUITE:-$root/eda/oss-cad-suite}")
orfs=$(realpath -m "${ORFS_ROOT:-$root/eda/OpenROAD-flow-scripts}")
platform=${NANGATE45_DIR:-$orfs/tools/OpenROAD/test/Nangate45}
benches=${BENCHMARK_ROOT:-$repo/../benchmarks}
ubuntu=${UBUNTU_MIRROR:-https://archive.ubuntu.com/ubuntu}
spike_rev=78cc59e5ef665e37cb397f14d32713a85f56bde3
softfloat_rev=afdc157e71f0d97508301ac0965defead49c679b
spike_bin="$root/spike-$spike_rev/bin"
jobs=${JOBS:-4}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || fail 'JOBS must be a positive integer'
[[ "$root" != / && "$root" != "$repo" ]] || fail 'Use a dedicated RV32_TOOLS_DIR'
[[ "$root" != *[[:space:]]* && "$repo" != *[[:space:]]* ]] || fail 'Use paths without whitespace for Make and Spike'
[[ "$ubuntu" == https://* ]] || fail 'UBUNTU_MIRROR must use https'

# Only export tool paths. Keep the bundled Python and shared libraries isolated.
dirs="$spike_bin:$local_bin:$suite/bin:$root/eda/bin:$orfs/tools/install/OpenROAD/bin"
export PATH="$dirs:$PATH"
need() {
    local cmd
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null || fail "Missing $cmd. See docs/manual.md for prerequisites."
    done
}
need make python3 gcc g++ perl
if (( !check )); then
    need curl tar sha256sum
    mkdir -p "$cache"
fi

# Never unpack a partial or unverified download. Keep completed archives for reuse.
fetch() {
    local url=$1 file=$2 digest=$3
    [[ "$(uname -sm)" == 'Linux x86_64' ]] || fail 'Provide preinstalled tools on other platforms.'
    if [[ -f "$file" ]] && echo "$digest  $file" | sha256sum -c --status; then
        return
    fi
    echo "Fetching ${file##*/}"
    curl -fLSs --proto '=https' --retry 3 --retry-all-errors --connect-timeout 20 \
        --speed-limit 1024 --speed-time 60 \
        -o "$file.part" "$url"
    echo "$digest  $file.part" | sha256sum -c - || fail "Checksum mismatch for $url"
    mv "$file.part" "$file"
}

# Jammy packages are extracted into a private prefix, never installed via dpkg.
unpack_deb() {
    local file="$cache/${1##*/}"
    need dpkg-deb
    fetch "${ubuntu%/}/pool/$1" "$file" "$2"
    dpkg-deb -x "$file" "$root/local"
}

if (( !check )); then
    if [[ -n "${OSS_CAD_SUITE:-}" ]]; then
        [[ -x "$suite/bin/iverilog" && -x "$suite/bin/verilator" ]] || fail "Invalid OSS_CAD_SUITE: $suite"
    elif ! (need iverilog vvp verilator) 2>/dev/null; then
        archive=oss-cad-suite-linux-x64-20260707.tgz
        fetch "https://github.com/YosysHQ/oss-cad-suite-build/releases/download/2026-07-07/$archive" \
            "$cache/$archive" 8e5a7b88a2e9dc7bfe80e8c4bdecbcfd43d788052bb8b2ef7de319f68286cad1
        mkdir -p "$root/eda"
        tar -xzf "$cache/$archive" -C "$root/eda"
    fi
fi

need iverilog vvp verilator
iverilog -V 2>&1 | sed -n '1p'
vvp -V 2>&1 | sed -n '1p'
verilator --version

if (( !rtl_only )); then
    need git
    if (( !check )); then
        if ! command -v riscv64-unknown-elf-gcc >/dev/null ||
           ! command -v riscv64-unknown-elf-objdump >/dev/null; then
            unpack_deb universe/b/binutils-riscv64-unknown-elf/binutils-riscv64-unknown-elf_2.35.1-0ubuntu1_amd64.deb \
                e843ec1406f5ddfd19fb517c6328ec2ec71481949126986bd9d2502cfb347267
        fi
        if ! command -v riscv64-unknown-elf-gcc >/dev/null; then
            unpack_deb universe/g/gcc-riscv64-unknown-elf/gcc-riscv64-unknown-elf_10.2.0-0ubuntu1_amd64.deb \
                3385ad3d2e8f9b076fe73a2559393ff34f14c51556ec2f3595f042d6e6e06bfb
        fi
        # The relocated Jammy GCC searches <prefix>/<target>/bin for as and ld.
        # Debian installs those tools in <prefix>/lib/<target>/bin instead.
        target="$root/local/usr/riscv64-unknown-elf"
        if [[ -x "$local_bin/riscv64-unknown-elf-gcc" && ! -e "$target" ]]; then
            ln -s lib/riscv64-unknown-elf "$target"
        fi
        if ! command -v dtc >/dev/null; then
            unpack_deb main/d/device-tree-compiler/device-tree-compiler_1.6.1-1_amd64.deb \
                57dfb282f956fed9e32b92849acbc00ed08feca868a5d21f95afaa75d254243b
        fi
        if ! command -v spike >/dev/null; then
            fetch "https://codeload.github.com/riscv-software-src/riscv-isa-sim/tar.gz/$spike_rev" \
                "$cache/spike-$spike_rev.tar.gz" 05dc3b077fb9d641fed0d148999eda69808274e1db1e306dddd3b1c731a7ed1d
            fetch "https://codeload.github.com/ucb-bar/berkeley-softfloat-3/tar.gz/$softfloat_rev" \
                "$cache/softfloat-$softfloat_rev.tar.gz" fe5b8f89b44a706c16d1b780dbc8ea119f6e341c3b8d3b3e0952e0e98ba5a829
            work="$root/spike-$spike_rev"
            mkdir -p "$work/src/berkeley-softfloat-3" "$work/build" "$spike_bin"
            tar -xzf "$cache/spike-$spike_rev.tar.gz" --strip-components=1 -C "$work/src"
            tar -xzf "$cache/softfloat-$softfloat_rev.tar.gz" --strip-components=1 -C "$work/src/berkeley-softfloat-3"
            echo "Building Spike ($jobs jobs, log: $work/build.log)"
            (
                cd "$work/build"
                ../src/configure --prefix="$work" --without-boost --without-boost-asio \
                    --without-boost-regex CXXFLAGS='-O1 -g0 -Wno-error' CFLAGS='-O1 -g0 -Wno-error'
                make -j"$jobs" spike
                install -m755 spike "$spike_bin/spike"
            ) >"$work/build.log" 2>&1
        fi
    fi
    need riscv64-unknown-elf-gcc riscv64-unknown-elf-objdump dtc spike
    riscv64-unknown-elf-gcc --version | sed -n '1p'
    riscv64-unknown-elf-objdump --version | sed -n '1p'
    if (( !check )); then
        printf 'int main(void) { return 0; }\n' | riscv64-unknown-elf-gcc -x c - \
            -march=rv32im -mabi=ilp32 -ffreestanding -nostdlib -Wl,-e,main -lgcc -o /dev/null \
            || fail 'Cannot compile and link RV32IM with this GCC/binutils installation.'
    fi
    dtc -v
    spike --help 2>&1 | sed -n '1p'
fi

if command -v yosys >/dev/null && yosys -m slang -Q -p 'help read_slang' >/dev/null 2>&1; then
    yosys -V
else
    echo 'Optional synthesis unavailable: need Yosys with slang.'
fi
if command -v openroad >/dev/null; then
    openroad -version || echo 'Optional OpenROAD failed to start.'
else
    echo 'Optional STA unavailable: set ORFS_ROOT or add openroad to PATH.'
fi
if [[ -d "$platform" ]]; then
    platform=$(realpath "$platform")
    echo "Nangate45: $platform"
    for name in Nangate45{_tech.lef,_stdcell.lef,_typ.lib,.rc,.tracks}; do
        [[ -f "$platform/$name" ]] || echo "Optional STA missing $name"
    done
fi
if [[ -d "$benches" ]]; then
    benches=$(realpath "$benches")
    echo "External workloads: $benches"
    for name in coremark_im aes_sha compression fft image mergesort; do
        [[ -f "$benches/$name.elf" ]] || echo "Missing external input: $name.elf"
    done
fi
if (( !check )); then
    {
        printf '# Generated by scripts/setup.sh. Source this file from Bash.\n'
        printf 'export PATH=%q:"$PATH"\n' "$dirs"
        if [[ -d "$platform" ]]; then printf 'export NANGATE45_DIR=%q\n' "$platform"; fi
        if [[ -d "$benches" ]]; then printf 'export BENCHMARK_ROOT=%q\n' "$benches"; fi
    } >"$root/env.sh.new"
    mv "$root/env.sh.new" "$root/env.sh"
    printf 'Activate in this shell with:\nsource %q\n' "$root/env.sh"
fi
