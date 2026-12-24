# Build NerdOS (Rust) for the NerdQAxe++ with the standard 320x170 display
# layout (the built-in 1.9" / 2.8" panel), using the local ESP-IDF + esp Rust
# toolchain.
#
# The 480x320 build lives in build\ (build_480x320.ps1); this one uses
# build_320x170\ so both images can coexist and switching does not rebuild
# everything from scratch.
#
# Usage:
#   .\build_320x170.ps1                              # plain build
#   .\build_320x170.ps1 -Factory                     # + NVS config + merged image
#   .\build_320x170.ps1 -Factory -Config my.cvs      # use another provisioning CSV
#
# Output: build_320x170\esp-miner.bin, build_320x170\www.bin
#         with -Factory: esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin (offset 0x0)

param(
    # Also generate the NVS config (from the CSV) and merge the factory image.
    [switch]$Factory,
    # Provisioning CSV; default is the board file shipped in the repo.
    [string]$Config = 'NERDQAXEPLUS2.cvs',
    # Merged image name (only used with -Factory).
    [string]$Output = 'esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin'
)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $MyInvocation.MyCommand.Path)

$idf = $env:IDF_PATH
if (-not $idf) { $idf = 'C:\esp\v5.3.6\esp-idf' }
if (-not (Test-Path (Join-Path $idf 'export.ps1'))) {
    throw "ESP-IDF not found at '$idf' (set IDF_PATH)"
}

# Sets PATH for the Xtensa GCC, Python, CMake, Ninja and esptool.
. (Join-Path $idf 'export.ps1') | Out-Null

$env:BOARD = 'NERDQAXEPLUS2'
$env:BIGSCREEN = '0'
$env:RUSTUP_TOOLCHAIN = 'esp'

# cargo/rustup shims (rust_core's CMakeLists does find_program(CARGO cargo)).
$cargoBin = Join-Path $env:USERPROFILE '.cargo\bin'
if (Test-Path (Join-Path $cargoBin 'cargo.exe')) {
    $env:PATH = "$cargoBin;$env:PATH"
}

# bindgen loads libclang and its sibling LLVM DLLs from this directory.
$clangBin = Join-Path $env:USERPROFILE '.rustup\toolchains\esp\xtensa-esp32-elf-clang\esp-clang\bin'
if (Test-Path (Join-Path $clangBin 'libclang.dll')) {
    $env:PATH = "$clangBin;$env:PATH"
    $env:LIBCLANG_PATH = $clangBin
}

$py = Join-Path $env:IDF_PYTHON_ENV_PATH 'Scripts\python.exe'
if (-not (Test-Path $py)) { $py = (Get-Command python).Source }
$idfPy = Join-Path $idf 'tools\idf.py'
$buildDir = 'build_320x170'

# The Web UI is taken from main\http_server\axe-os\dist (already built) so the
# 320x170 image needs neither npm nor the node toolchain.
$webArg = '-DBUILD_WEB=OFF'

if (Test-Path (Join-Path $buildDir 'CMakeCache.txt')) {
    & $py $idfPy -B $buildDir $webArg reconfigure
} else {
    # A leftover directory from an interrupted configure blocks set-target
    # (idf.py refuses to fullclean a non-CMake directory); it is only ours.
    if (Test-Path $buildDir) { Remove-Item -Recurse -Force -LiteralPath $buildDir }
    & $py $idfPy -B $buildDir $webArg set-target esp32s3
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $py $idfPy -B $buildDir build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ''
Write-Host "Firmware: $buildDir\esp-miner.bin"
Write-Host "Web UI:   $buildDir\www.bin"

if (-not $Factory) {
    Write-Host "Merge:    .\merge_480x320.ps1 -BuildDir $buildDir -Output <file>"
    Write-Host "Factory:  .\build_320x170.ps1 -Factory   (NVS config + merged image)"
    exit 0
}

# --- factory image: NVS config at 0x9000 + bootloader/table/app/www/ota -----
if (-not (Test-Path -LiteralPath $Config)) { throw "provisioning CSV '$Config' not found" }

# nvs partition size from partitions.csv (nvs, data, nvs, 0x9000, 0x6000)
$nvsSize = '0x6000'
$gen = Join-Path $idf 'components\nvs_flash\nvs_partition_generator\nvs_partition_gen.py'
if (-not (Test-Path $gen)) { throw "nvs_partition_gen.py not found at '$gen'" }

$cfgBin = Join-Path $buildDir 'config.bin'
& $py $gen generate $Config $cfgBin $nvsSize
if ($LASTEXITCODE -ne 0) { throw "nvs_partition_gen failed ($LASTEXITCODE)" }

Write-Host ("NVS config: {0} -> {1} ({2} bytes)" -f $Config, $cfgBin, (Get-Item $cfgBin).Length)

& (Join-Path $PSScriptRoot 'merge_480x320.ps1') -BuildDir $buildDir -Config $cfgBin -Output $Output
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }