# Restore, build, test and publish everything.   Usage:  ./build.ps1   (add -SkipTests to skip the tests)
param([switch]$SkipTests)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

dotnet restore
dotnet build -c Release --no-restore
if (-not $SkipTests) { dotnet test -c Release --no-build }

dotnet publish src/BarcodeAttendance.Api -c Release --no-build -o artifacts/api
dotnet publish src/WebApplicationQR-CodeStudent -c Release --no-build -o artifacts/web
Write-Host "Done. Published to ./artifacts/api and ./artifacts/web"
