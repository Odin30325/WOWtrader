#!/usr/bin/env bash
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
echo "============================================================"
echo "  Forever Market Audit v2.0 - Actualizador Rápido (Linux)"
echo "============================================================"
echo "Descargando precios actualizados desde wowtrader.netlify.app..."
curl -fL "https://wowtrader.netlify.app/api/addon/export?houseId=110" -o "$DIR/ForeverMarketData.lua.tmp"
mv -f "$DIR/ForeverMarketData.lua.tmp" "$DIR/ForeverMarketData.lua"
echo ""
echo "[OK] ForeverMarketData.lua actualizado con los precios de esta hora!"
echo "     Si ya estás dentro de WoW: Forever, escribe /reload en el chat."
