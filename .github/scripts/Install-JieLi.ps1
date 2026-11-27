# SPDX-License-Identifier: GPL-3.0-only WITH GPL-3.0-linking-exception
# Installs the JieLi 2.5.3 toolchain on a CI Windows machine with no clicks.
# The installer is Inno Setup, which hangs when run silently, so its files are
# unpacked with innoextract instead of running it.
# Writes the pi32 folder (the one holding bin/clang.exe) to $env:GITHUB_OUTPUT.
$ErrorActionPreference = 'Stop'
$url = 'https://jl-update.oss-cn-shenzhen.aliyuncs.com/2.5.3.exe'
$innoUrl = 'https://github.com/dscharrer/innoextract/releases/download/1.9/innoextract-1.9-windows.zip'
$expectedClang = 'd4bc97cf421c1ccc373dd8924ce88720ff7457b3f1478d15df4aeda6ae923bce'
$out = 'C:\JL_extract'

function Find-Pi32 {
    if (!(Test-Path $out)) { return $null }
    $hit = Get-ChildItem -Path $out -Recurse -Filter clang.exe -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq 'bin' -and (Test-Path (Join-Path $_.Directory.FullName 'pi32v2-ld.exe')) } |
        Select-Object -First 1
    if ($hit) { return $hit.Directory.Parent.FullName }
    return $null
}

function Download($from, $to) {
    Write-Host "Downloading $from"
    curl.exe --fail --location --retry 3 --silent --show-error --output $to $from
    if ($LASTEXITCODE) { throw "Download failed ($LASTEXITCODE): $from" }
}

$pi32 = Find-Pi32
if ($pi32) { Write-Host 'Using cached toolchain.' }
else {
    $installer = Join-Path $env:RUNNER_TEMP 'jl-2.5.3.exe'
    Download $url $installer
    Write-Host ("Installer SHA-256 {0}" -f (Get-FileHash $installer -Algorithm SHA256).Hash)

    $innoZip = Join-Path $env:RUNNER_TEMP 'innoextract.zip'
    $innoDir = Join-Path $env:RUNNER_TEMP 'innoextract'
    Download $innoUrl $innoZip
    Expand-Archive -Path $innoZip -DestinationPath $innoDir -Force
    $inno = Get-ChildItem $innoDir -Recurse -Filter innoextract.exe | Select-Object -First 1
    if (!$inno) { throw 'innoextract.exe not found in its release zip.' }

    & $inno.FullName --info $installer
    & $inno.FullName --extract --silent --output-dir $out $installer
    Write-Host "innoextract exit code $LASTEXITCODE"
    $pi32 = Find-Pi32
}
if (!$pi32) {
    Write-Host "No bin/clang.exe next to pi32v2-ld.exe. Top of $out :"
    if (Test-Path $out) { Get-ChildItem $out -Recurse -Depth 3 | Select-Object -First 80 | ForEach-Object { Write-Host "  $($_.FullName)" } }
    throw 'JieLi toolchain install failed.'
}
$hash = (Get-FileHash (Join-Path $pi32 'bin/clang.exe') -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Host "Toolchain: $pi32 (clang.exe $hash)"
if ($hash -ne $expectedClang) { throw 'clang.exe SHA-256 does not match the 2.5.3 toolchain the SDK expects.' }
"pi32=$pi32" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
