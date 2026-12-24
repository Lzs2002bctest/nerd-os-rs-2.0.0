# Merge the build outputs into one factory image for the NerdQAxe++
# 480x320 display build (NerdOS Rust 2.0.0, BOARD=NERDQAXEPLUS2).
#
# Usage:  .\merge_480x320.ps1 [-Output <file>] [-Config <config.bin>]
# Output: esp-miner-factory-NerdQAxe++-2.0.0-480x320.bin

param(
    [string]$Output = 'esp-miner-factory-NerdQAxe++-2.0.0-480x320.bin',
    [string]$Config = '',
    [string]$BuildDir = 'build'
)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $MyInvocation.MyCommand.Path)

# Python of the ESP-IDF environment carries esptool / esptool.py.
$idf = $env:IDF_PATH
if (-not $idf) { $idf = 'C:\m\idf-extract\esp-idf-v5.3.6' }
$pyEnvPath = $env:IDF_PYTHON_ENV_PATH
if (-not $pyEnvPath) { $pyEnvPath = 'C:\m\esp-tools-5.3\python_env\idf5.3_py3.11_env' }
$py = Join-Path $pyEnvPath 'Scripts\python.exe'
if (Test-Path $py) {
    $esptool = @($py, '-m', 'esptool')
} else {
    $esptool = @('esptool.py')
}

# Flash addresses, as partitions.csv (bootloader 0x0, table 0x8000,
# NVS 0x9000, app 0x10000, www 0x410000, ota data 0xf10000).
$boot      = @('0x0',      "$BuildDir\bootloader\bootloader.bin")
$table     = @('0x8000',   "$BuildDir\partition_table\partition-table.bin")
$app       = @('0x10000',  "$BuildDir\esp-miner.bin")
$www       = @('0x410000', "$BuildDir\www.bin")
$ota       = @('0xf10000', "$BuildDir\ota_data_initial.bin")

$parts = @($boot, $table)
if ($Config) {
    if (-not (Test-Path -LiteralPath $Config)) { throw "config image '$Config' not found" }
    $parts += ,@('0x9000', (Resolve-Path -LiteralPath $Config).Path)
}
$parts += @($app, $www, $ota)

# Fail early and clearly instead of letting esptool complain.
foreach ($p in $parts) {
    if (-not (Test-Path -LiteralPath $p[1])) {
        throw "missing '$($p[1])' - build that display mode first (build_480x320.ps1 / build_320x170.ps1)"
    }
}

$args = @('--chip', 'esp32s3', 'merge_bin',
          '-o', $Output,
          '--flash_mode', 'dio', '--flash_size', '16MB', '--flash_freq', '80m')
foreach ($p in $parts) { $args += $p[0]; $args += $p[1] }

$exe, $rest = $esptool[0], @($esptool[1..($esptool.Count - 1)]) + $args
& $exe @rest
if ($LASTEXITCODE -ne 0) { throw "esptool merge_bin failed ($LASTEXITCODE)" }

$f = Get-Item -LiteralPath $Output
Write-Host ''
Write-Host ("Merged: {0}" -f $f.FullName)
Write-Host ("Size:   {0} bytes ({1:N0} KB)" -f $f.Length, ($f.Length / 1KB))
Write-Host 'Flash at offset 0x0:  esptool.py --chip esp32s3 -p COMx write_flash 0x0 <file>'