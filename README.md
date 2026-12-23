<div align="center">
  <img src="public/mad-city-logo.jpg" alt="MAD CITY Trade Terminal" width="140" style="border-radius: 16px;" />
  <h1>MAD CITY — Trade Terminal (WoW: Forever)</h1>
  <p>
    <strong>Plataforma Web + Addon In-Game v2.1 + Servidor MCP para IAs</strong><br/>
    Comparador de las 3 Casas de Subastas (Alianza · Horda · Goblins -15%), Laboratorio de las 12 Profesiones (2,310 recetas oficiales), Analizador de Cajones Arrebatados e Histórico de Velas OHLC para <strong>World of Warcraft: Forever</strong> (<code>1.60.1</code> · Interface <code>16001</code>).
  </p>
  <p>
    <a href="https://wowtrader.netlify.app"><strong>🌐 Abrir Web en Vivo (wowtrader.netlify.app)</strong></a> ·
    <a href="https://wowtrader.netlify.app/api/mcp"><strong>🤖 Endpoint MCP (/api/mcp)</strong></a> ·
    <a href="https://wowtrader.netlify.app/api/addon/export?houseId=110"><strong>📦 Descargar ForeverMarketData.lua</strong></a>
  </p>
</div>

---

## 1. Funcionalidades Principales

### 🌐 Plataforma Web (`https://wowtrader.netlify.app`)
- **Comparador de 3 Subastas (Alianza `#110` · Horda `#113` · Goblins `#116`)**:
  - Muestra el precio suelo real **P10 Anti-Bait** (descarta automáticamente subastas trampa de 1c) y el stock disponible en las tres casas simultáneamente.
  - Calcula automáticamente el ingreso neto tras la **comisión del 15% de la Casa de Subastas Neutral de los Goblins** y genera el veredicto (`¡Goblins! +XX%`, `Mercado Vacío` o `Mejor en Facción`).
  - Paginación ligera de **10 en 10**, buscador instantáneo y filtro **`Solo Conviene en Goblins (-15% cut)`**.
- **Laboratorio de las 12 Profesiones (2,310 Recetas Oficiales de `static-forever-us`)**:
  - Cubre **Ingeniería, Minería, Alquimia, Herrería, Cocina, Sastrería, Peletería, Encantamiento, Primeros auxilios, Pesca, Herboristería y Desuello**.
  - Los costos de materiales se calculan estrictamente con tu casa seleccionada (`Alianza #110`, `Horda #113` o `Goblins #116`) + precios oficiales de vendedor **`[NPC]`** para suministros.
  - Cada tarjeta muestra la **comparativa de venta neta y ganancia en las 3 casas** (`Alianza -5%`, `Horda -5%`, `Goblins -15%`) y destaca **`¡Mejor en Goblins!`** cuando conviene vender el crafteo en la subasta neutral.
  - **Motor de Flujo de Ventas (`uds/h` y `uds/día`)**: Clasifica cada receta en `Venta Rápida`, `Flujo Medio` o `Venta Lenta` y permite ordenar por **Mejor Oportunidad (ROI + Flujo)**, **Mayor Flujo**, **Mayor ROI %** o **Ganancia/Hora**.
- **Histórico de Mercado con Velas Japonesas OHLC (TradingView / MarketCap)**:
  - Gráfico interactivo con selector **`Velas 1D (Diario)`**, **`Velas 4H`** y **`Línea MarketCap`**, mostrando Apertura, Mínimo, Máximo, Cierre y Volumen por día.
  - Tarjetas comparativas de las 3 casas, soporte/techo histórico y tabla resumen diario.

---

### 🧩 Addon In-Game: `ForeverMarketAudit v2.1` (`addon/ForeverMarketAudit/`)
Compatible con **Windows, Linux (Steam/Proton) y macOS** (`Interface: 16001` · 100% ToS-Compliant):
- **Ventana Principal In-Game (`/fma`) + Botón en Minimapa**:
  - **1. Radar de Mercado** con filtro **`Solo Arbitraje Goblins (-15%)`** y paginación 10 por hoja.
  - **2. Laboratorio de Profesiones** con filtro por tus profesiones y ordenamiento por ROI + Flujo.
  - **3. Menú de Opciones (`/fma options`)**: Checkboxes para las 12 profesiones, botón **"Detectar mis profesiones"** y control granular de qué mostrar en cada tooltip.
- **Tooltips Inteligentes en Vivo**:
  - Prioriza el precio **`[EN VIVO]`** capturado directamente al navegar la Casa de Subastas (`AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` + `C_AuctionHouse`).
  - **Comparador de 3 Subastas (Alianza / Horda / Goblins `-15%`)** integrado en cada objeto.
  - **Analizador Dinámico de Cajones Arrebatados**: Al pasar el cursor sobre cualquier cajón (incluso en la subasta), calcula cuánto cuesta llenarlo con cada material posible, marca la opción **`[MEJOR]`** y muestra el ahorro total.
  - **Posibles Crafteos por Material**: Muestra qué crafteos rentables de tus profesiones usan el objeto sobre el que pasas el cursor.
- **Actualizadores de 1 Clic**: Incluye `ActualizarPrecios.bat` (Windows) y `ActualizarPrecios.sh` (Linux/macOS) para descargar los precios de la última hora directo a la carpeta del addon.

---

### 🤖 Servidor MCP Remoto para IAs (`https://wowtrader.netlify.app/api/mcp`)
Conecta **Claude Web/Desktop, ChatGPT (MCP), Cursor, Windsurf, VS Code o Antigravity** directamente a los datos en vivo de *WoW: Forever* sin instalar nada:

```json
{
  "mcpServers": {
    "mad-city-wowtrader": {
      "url": "https://wowtrader.netlify.app/api/mcp"
    }
  }
}
```

**Herramientas expuestas (`tools`):**
1. `search_market_items` — Precios P10 en Alianza, Horda y Goblins (`-15%`) + veredicto.
2. `get_goblin_opportunities` — Top arbitrajes comprando en tu facción y vendiendo en Goblins.
3. `analyze_crafting_recipes` — 2,310 recetas oficiales con costo de materiales, venta en 3 casas, ROI y flujo `uds/h`.
4. `get_item_price_history` — Velas diarias OHLC (apertura, mínimo, máximo, cierre y volumen).
5. `compare_crate_options` — Compara el costo exacto de llenar un Cajón Arrebatado con distintas opciones.

---

## 2. Arquitectura y Estructura del Proyecto

- `src/lib/db.ts`: Motor SQLite/Supabase, comparador de 3 subastas (`getCrossFactionPricesMap`), velas OHLC diarias y análisis de las 2,310 recetas (`getProfessionsLab`).
- `src/lib/ingester.ts` & `worker/poller.ts`: Poller oficial contra Blizzard (`dynamic-forever-us` + `static-forever-us`) para Houses `#110` (Alianza), `#113` (Horda) y `#116` (Goblins).
- `src/lib/stats.ts`: Algoritmo anti-manipulación `p10_price` ponderado por volumen.
- `src/lib/lua-exporter.ts` & `src/app/api/addon/export/route.ts`: Generador auto-actualizable de `ForeverMarketData.lua` v2.1.
- `src/app/api/mcp/route.ts`: Servidor MCP Remoto (Streamable HTTP / JSON-RPC 2.0).
- `src/components/IntradayChart.tsx`: Gráfico interactivo de Velas Japonesas OHLC + MarketCap con TradingView Lightweight Charts.
- `addon/ForeverMarketAudit/`: Addon modular Lua (`Core.lua`, `TooltipEngine.lua`, `OptionsPanel.lua`, `MainWindow.lua`, `ForeverMarketAudit.lua`).

---

## 3. Comandos Locales

```bash
# 1. Descargar precios actuales de las 3 Casas de Subastas (Alianza #110, Horda #113, Goblins #116)
npm run ingest

# 2. Iniciar el Dashboard Web en http://localhost:3000
npm run dev

# 3. Compilar para producción
npm run build
```
