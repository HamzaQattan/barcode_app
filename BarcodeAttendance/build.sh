#!/usr/bin/env bash
# Restore, build, test and publish everything.   Usage: ./build.sh [--skip-tests]
set -euo pipefail
cd "$(dirname "$0")"

dotnet restore
dotnet build -c Release --no-restore
if [[ "${1:-}" != "--skip-tests" ]]; then dotnet test -c Release --no-build; fi

dotnet publish src/BarcodeAttendance.Api -c Release --no-build -o artifacts/api
dotnet publish src/WebApplicationQR-CodeStudent -c Release --no-build -o artifacts/web
echo "Done. Published to ./artifacts/api and ./artifacts/web"
