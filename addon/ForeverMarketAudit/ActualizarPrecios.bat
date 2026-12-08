@echo off
chcp 65001 >nul
echo ============================================================
echo   Forever Market Audit v2.0 - Actualizador Rapido (Windows)
echo ============================================================
echo Descargando precios actualizados desde wowtrader.netlify.app...
curl -fL "https://wowtrader.netlify.app/api/addon/export?houseId=110" -o "%~dp0ForeverMarketData.lua.tmp"
if %errorlevel% neq 0 (
    echo [ERROR] No se pudo descargar la base de datos. Revisa tu conexion a internet.
    del "%~dp0ForeverMarketData.lua.tmp" 2>nul
    pause
    exit /b 1
)
move /Y "%~dp0ForeverMarketData.lua.tmp" "%~dp0ForeverMarketData.lua" >nul
echo.
echo [OK] ForeverMarketData.lua actualizado con los precios de esta hora!
echo      Si ya estas dentro de WoW: Forever, escribe /reload en el chat.
echo.
pause
