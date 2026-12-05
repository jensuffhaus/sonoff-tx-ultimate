# TX Ultimate Release Builder
# Builds txultimate.tapp and packages it with txultimate.json into dist\txultimate-<version>.zip
# The version is the latest git tag unless -Version is given.
#
# Usage:   .\build-release.ps1 [-Version v1.0.0] [-Force]
# From CMD: build-release.bat
#
# Typical flow:
#   git tag v1.0.1
#   .\build-release.ps1
#   git push origin v1.0.1      (then create the GitHub release and attach the zip)

param(
    [string]$Version,
    [switch]$Force   # build even if HEAD is not the tagged commit or the working tree is dirty
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$ProjectName = "txultimate"
$OutputDir = "dist"
$TappFile = "$OutputDir\$ProjectName.tapp"
$ConfigFile = "src\txultimate.json"

Write-Host "TX Ultimate Release Builder" -ForegroundColor Cyan
Write-Host "===========================" -ForegroundColor Cyan
Write-Host ""

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "Error: git was not found on PATH." -ForegroundColor Red
    exit 1
}

# Work out the version
if (-not $Version) {
    $Version = (git tag --list --sort=-v:refname | Select-Object -First 1)
    if (-not $Version) {
        Write-Host "Error: no git tags found. Create one first, e.g. 'git tag v1.0.0', or pass -Version." -ForegroundColor Red
        exit 1
    }
    Write-Host "Latest tag: $Version" -ForegroundColor Green
} else {
    Write-Host "Using version: $Version" -ForegroundColor Green
}

# The zip should match the tagged source
$problems = @()
$null = git rev-parse -q --verify "refs/tags/$Version"
if ($LASTEXITCODE -ne 0) {
    $problems += "Tag '$Version' does not exist."
} else {
    $tagCommit = (git rev-list -n 1 $Version)
    $headCommit = (git rev-parse HEAD)
    if ($tagCommit -ne $headCommit) {
        $problems += "HEAD is not at tag '$Version'. The build would not match the tag."
    }
}
if (git status --porcelain) {
    $problems += "The working tree has uncommitted changes."
}

if ($problems.Count -gt 0) {
    foreach ($p in $problems) {
        Write-Host "  - $p" -ForegroundColor Yellow
    }
    if (-not $Force) {
        Write-Host ""
        Write-Host "Fix the above, or re-run with -Force to build anyway." -ForegroundColor Red
        exit 1
    }
    Write-Host "Continuing because -Force was given." -ForegroundColor Yellow
}
Write-Host ""

# Config file must exist
if (-not (Test-Path $ConfigFile)) {
    Write-Host "Error: $ConfigFile not found." -ForegroundColor Red
    exit 1
}

# Build the .tapp (child process so the execution policy cannot block it)
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\build-tapp.ps1"
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $TappFile)) {
    Write-Host "Error: building the .tapp failed." -ForegroundColor Red
    exit 1
}

# Stage and zip
$Staging = Join-Path $OutputDir "release-staging"
$ZipFile = Join-Path $OutputDir "$ProjectName-$Version.zip"

if (Test-Path $Staging) { Remove-Item $Staging -Recurse -Force }
New-Item -ItemType Directory -Path $Staging | Out-Null
Copy-Item $TappFile $Staging
Copy-Item $ConfigFile $Staging

if (Test-Path $ZipFile) { Remove-Item $ZipFile -Force }
Compress-Archive -Path (Join-Path $Staging "*") -DestinationPath $ZipFile
Remove-Item $Staging -Recurse -Force

$size = [math]::Round((Get-Item $ZipFile).Length / 1KB, 2)
Write-Host ""
Write-Host "SUCCESS!" -ForegroundColor Green
Write-Host "Release package: $ZipFile ($size KB)" -ForegroundColor White
Write-Host "Contents: $ProjectName.tapp, $ProjectName.json" -ForegroundColor White
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. git push origin $Version" -ForegroundColor White
Write-Host "  2. On GitHub: Releases -> Draft a new release -> choose tag $Version" -ForegroundColor White
Write-Host "  3. Attach $ZipFile and publish" -ForegroundColor White
