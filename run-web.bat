@echo off
chcp 65001 >nul
title Barcode Web Portal - Live Dev Server
cd /d "%~dp0BarcodeAttendance\src\WebApplicationQR-CodeStudent"

echo ========================================================
echo   Barcode Web Portal (http://localhost:5267)
echo   - Browser will open automatically.
echo   - Press Ctrl+C in this window to stop the server.
echo ========================================================
echo.

dotnet watch run --launch-profile http
if errorlevel 1 (
    echo.
    echo [Error] Could not start the web portal. Check the message above.
    pause
)
