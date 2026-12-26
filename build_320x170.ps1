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
    # Target board, as the BOARD compile definition; see "Supported boards" in
    # readme.md (NERDAXEGAMMA, NERDQX, NERDHAXEGAMMA, ...).
    [string]$Board = 'NERDQAXEPLUS2',
    # Provisioning CSV; default is the board file shipped in the repo.
    [string]$Config = 'NERDQAXEPLUS2.cvs',
    # Merged image name (only used with -Factory); default depends on the layout.
    [string]$Output = '',
    # Build the 480x320 layout (LilyGO T-Display-S3 3.5") instead of 320x170.
    [switch]$BigScreen,
    # Build directory; default is build_320x170 (build\ for -BigScreen).
    [string]$BuildDir = ''
)

# Native tools (git's sh, cmake) write warnings to stderr; with 'Stop'
# PowerShell would turn those into terminating errors. Rely on $LASTEXITCODE.
$ErrorActionPreference = 'Continue'
Set-Location -LiteralPath (Split-Path -Parent $MyInvocation.MyCommand.Path)

$idf = $env:IDF_PATH
if (-not $idf -or -not (Test-Path (Join-Path $idf 'tools\idf.py'))) {
    $idf = $null
    foreach ($c in @('C:\m\idf-extract\esp-idf-v5.3.6', 'C:\esp\v5.3.6\esp-idf')) {
        if (Test-Path (Join-Path $c 'tools\idf.py')) { $idf = $c; break }
    }
}
if (-not $idf) { throw "ESP-IDF not found (set IDF_PATH to an esp-idf 5.3.x tree)" }

$pyEnv = $env:IDF_PYTHON_ENV_PATH
if (-not $pyEnv -or -not (Test-Path (Join-Path $pyEnv 'Scripts\python.exe'))) {
    foreach ($c in @('C:\m\esp-tools-5.3\python_env\idf5.3_py3.11_env',
                     'C:\Espressif\python_env\idf5.3_py3.11_env')) {
        if (Test-Path (Join-Path $c 'Scripts\python.exe')) { $pyEnv = $c; break }
    }
}
if ($pyEnv) { $env:IDF_PYTHON_ENV_PATH = $pyEnv }

# Component Manager cache: the default %LOCALAPPDATA%\Espressif\...\Cache cannot
# be written by python.exe on this machine (WinError 5 = access denied), which
# aborts configure while it unpacks mdns. Use a copy next to the IDF tools.
foreach ($c in @('C:\m\esp-tools-5.3\cm-cache', (Join-Path $PSScriptRoot '.cmcache'))) {
    if (Test-Path -LiteralPath $c) { $env:IDF_COMPONENT_CACHE_PATH = $c; break }
}

# Sets PATH for the Xtensa GCC, Python, CMake, Ninja and esptool.
. (Join-Path $idf 'export.ps1') | Out-Null

# ccache's default cache (%LOCALAPPDATA%\ccache) is not usable for child
# processes here: every ccache call stalls instead of compiling. Use a cache
# under C:\m (or disable ccache) so the build can proceed.
foreach ($c in @('C:\m\ccache', (Join-Path $PSScriptRoot '.ccache')) ) {
    if (Test-Path -LiteralPath $c) { $env:CCACHE_DIR = $c; $env:CCACHE_TEMPDIR = $c; break }
}

$env:BOARD = $Board
$env:BIGSCREEN = if ($BigScreen) { '1' } else { '0' }
$env:RUSTUP_TOOLCHAIN = 'esp'

# cargo (rust_core's CMakeLists does find_program(CARGO cargo)); with a
# rustup-less install (C:\m\esp-rust) the registry cache comes from CARGO_HOME.
$cargoBin = $null
foreach ($c in @((Join-Path $env:USERPROFILE '.cargo\bin'), 'C:\m\.cargo\bin', 'C:\m\esp-rust\esp\bin')) {
    if (Test-Path (Join-Path $c 'cargo.exe')) { $cargoBin = $c; break }
}
if ($cargoBin) {
    $env:PATH = "$cargoBin;$env:PATH"
    if (-not $env:CARGO_HOME -and (Test-Path 'C:\m\.cargo\config.toml')) { $env:CARGO_HOME = 'C:\m\.cargo' }
    if (-not $env:RUSTUP_HOME -and (Test-Path 'C:\m\.rustup\settings.toml')) { $env:RUSTUP_HOME = 'C:\m\.rustup' }
}
# Host-linker workaround of the local install (used by dependency build scripts).
if (-not $env:RUSTC -and (Test-Path 'C:\m\tools\rustc-route.exe')) { $env:RUSTC = 'C:\m\tools\rustc-route.exe' }
if (Test-Path 'C:\m\mingw-binutils\mingw64\bin') { $env:PATH = "C:\m\mingw-binutils\mingw64\bin;$env:PATH" }

# bindgen loads libclang (and its sibling LLVM DLLs) from this directory.
$clangBin = $null
foreach ($c in @((Join-Path $env:USERPROFILE '.rustup\toolchains\esp\xtensa-esp32-elf-clang\esp-clang\bin'),
                 'C:\Espressif\tools\esp-clang-libs\esp-21.1.3_20260408\esp-clang\bin',
                 'C:\m\esp-rust\esp\xtensa-esp32-elf-clang\esp-clang\bin')) {
    if (Test-Path (Join-Path $c 'libclang.dll')) { $clangBin = $c; break }
}
if ($clangBin) {
    $env:PATH = "$clangBin;$env:PATH"
    $env:LIBCLANG_PATH = $clangBin
}

$py = Join-Path $env:IDF_PYTHON_ENV_PATH 'Scripts\python.exe'
if (-not (Test-Path $py)) { $py = (Get-Command python).Source }
$idfPy = Join-Path $idf 'tools\idf.py'
if ($BigScreen -and $Board -notin @('NERDQAXEPLUS2', 'NERDQX', 'NERDEKO', 'NERDOCTAXEGAMMA', 'Q1370')) {
    throw "the 480x320 layout is wired for NERDQAXEPLUS2, NERDQX, NERDEKO, NERDOCTAXEGAMMA and Q1370 only (see BIGSCREEN_BOARDS in CMakeLists.txt)"
}
$buildDir = if ($BuildDir) { $BuildDir }
    elseif ($BigScreen) { if ($Board -eq 'NERDQAXEPLUS2') { 'build' } else { "build_480x320_$Board" } }
    elseif ($Board -eq 'NERDQAXEPLUS2') { 'build_320x170' } else { "build_$Board" }
if (-not $Output) {
    # model names as the device reports them, with the Web UI's normalizeModel
    # applied (it turns the 'γ' of the gamma boards into 'Gamma', keeping the
    # hyphen), so the release asset name matches factoryNameCandidates
    $models = @{
        NERDQAXEPLUS2   = 'NerdQAxe++'
        NERDQAXEPLUS    = 'NerdQAxe+'
        NERDAXE         = 'NerdAxe'
        NERDAXEGAMMA    = 'NerdAxeGamma'
        NERDAXEGAIA     = 'NerdAxeGaia'
        NERDQX          = 'NerdQX'
        NERDHAXEGAMMA   = 'NerdHaxe-Gamma'
        NERDOCTAXEPLUS  = 'NerdOCTAXE+'
        NERDOCTAXEGAMMA = 'NerdOCTAXE-Gamma'
        NERDEKO         = 'NerdEKO'
    }
    $model = if ($models.ContainsKey($Board)) { $models[$Board] } else { $Board }
    $layout = if ($BigScreen) { '480x320' } else { '320x170' }
    $Output = "esp-miner-factory-$model-2.0.0-$layout.bin"
}

# The Web UI is taken from main\http_server\axe-os\dist (already built) so the
# 320x170 image needs neither npm nor the node toolchain.
$webArg = '-DBUILD_WEB=OFF'

# dist/ is not tracked by git (main\http_server\axe-os\.gitignore), so a fresh
# clone has no prebuilt Web UI and spiffsgen.py dies deep inside the build with
# "given base directory ... does not exist". Check it up front instead.
$webDist = Join-Path (Get-Location).Path 'main\http_server\axe-os\dist\axe-os'
if (-not (Test-Path -LiteralPath $webDist)) {
    Write-Host ''
    Write-Host "ERROR: Web UI dist not found: $webDist" -ForegroundColor Red
    Write-Host '       main\http_server\axe-os\dist is not tracked by git (fresh clone has none).'
    Write-Host '       Copy it from a checkout that already has it:'
    Write-Host '         Copy-Item "<other-checkout>\main\http_server\axe-os\dist" ".\main\http_server\axe-os\dist" -Recurse'
    Write-Host '       or build it from source:'
    Write-Host '         cd main\http_server\axe-os; npm ci; npm run build'
    exit 2
}

# A build directory copied from another checkout (or left over from a failed
# configure) cannot be reused: drop it instead of failing in CMake.
$cache = Join-Path $buildDir 'CMakeCache.txt'
if (Test-Path $buildDir) {
    $reuse = $false
    if (Test-Path $cache) {
        $homeLine = Select-String -LiteralPath $cache -Pattern '^CMAKE_HOME_DIRECTORY:INTERNAL=(.+)$' | Select-Object -First 1
        $cacheHome = if ($homeLine) { ($homeLine.Matches[0].Groups[1].Value -replace '/', '\').TrimEnd('\') } else { '' }
        $reuse = ($cacheHome -eq (Get-Location).Path.TrimEnd('\'))
        if (-not $reuse) { Write-Host "Stale $buildDir (configured for '$cacheHome') - removing" }
    }
    if (-not $reuse) { Remove-Item -Recurse -Force -LiteralPath $buildDir }
}

if (Test-Path $cache) {
    & $py $idfPy -B $buildDir $webArg reconfigure
} else {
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
# Without -Config the board's own file is used (NERDHAXEGAMMA.cvs for
# -Board NERDHAXEGAMMA), falling back to the Plus2 one.
if (-not $PSBoundParameters.ContainsKey('Config') -and (Test-Path -LiteralPath "$Board.cvs")) {
    $Config = "$Board.cvs"
}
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