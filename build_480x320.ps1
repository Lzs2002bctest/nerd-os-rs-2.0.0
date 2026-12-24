# Build NerdOS (Rust) for the NerdQAxe++ with the 480x320 display layout
# (LilyGO T-Display-S3 3.5") using the local ESP-IDF + esp Rust toolchain.
#
# Usage:  .\build_480x320.ps1
# Output: build\esp-miner.bin, build\www.bin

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
$env:BIGSCREEN = '1'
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

if (Test-Path 'build\CMakeCache.txt') {
    & $py $idfPy reconfigure
} else {
    & $py $idfPy set-target esp32s3
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $py $idfPy build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ''
Write-Host 'Firmware: build\esp-miner.bin'
Write-Host 'Web UI:   build\www.bin'