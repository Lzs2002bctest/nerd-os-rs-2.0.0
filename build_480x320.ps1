# Build NerdOS (Rust) for the NerdQAxe++ with the 480x320 display layout
# (LilyGO T-Display-S3 3.5") using the local ESP-IDF + esp Rust toolchain.
#
# The toolchain setup (IDF, python env, component cache, ccache, cargo,
# libclang) lives in build_320x170.ps1; this is the same build with
# BIGSCREEN=1 and the build\ directory.
#
# Usage:
#   .\build_480x320.ps1                   # plain build -> build\esp-miner.bin
#   .\build_480x320.ps1 -Factory          # + NVS config + merged image
#   .\build_480x320.ps1 -Factory -Config my.cvs
#
# Output: build\esp-miner.bin, build\www.bin
#         with -Factory: esp-miner-factory-NerdQAxe++-2.0.0-480x320.bin (0x0)

param(
    [switch]$Factory,
    [string]$Config = 'NERDQAXEPLUS2.cvs',
    [string]$Output = ''
)

& (Join-Path $PSScriptRoot 'build_320x170.ps1') -BigScreen -BuildDir 'build' `
    -Factory:$Factory -Config $Config -Output $Output
exit $LASTEXITCODE