import fs from "fs";
import path from "path";
import {
  fetchForeverAuctionHousesIndex,
  ingestBlizzardHouseSnapshot,
} from "../src/lib/ingester";
import { generateForeverMarketDataLua } from "../src/lib/lua-exporter";

async function runPollCycle(force = false) {
  const startTime = Date.now();
  const houseId = Number(process.env.DEFAULT_HOUSE_ID || 110);
  const rulesetId = Number(process.env.DEFAULT_RULESET_ID || 1);
  const region = process.env.BLIZZARD_REGION || "us";

  console.log(
    `\n[ForeverCloudPoller] Iniciando ciclo de auditoría | Región: ${region.toUpperCase()} | Ruleset: ${rulesetId} | House Primaria: ${houseId}`
  );

  try {
    const houses = await fetchForeverAuctionHousesIndex(rulesetId, region);
    console.log(
      `[ForeverCloudPoller] Casas de subasta únicas detectadas en dynamic-forever-${region}: ${houses
        .map((h) => `#${h.id} (${h.name})`)
        .join(", ")}`
    );
  } catch (err) {
    console.warn(
      `[ForeverCloudPoller] Aviso al consultar índice de rulesets:`,
      err
    );
  }

  // Ingestar las 3 Casas de Subastas principales en paralelo (110 = Alianza, 113 = Horda, 116 = Goblins/Aguasnegras)
  const [res, hordeRes, goblinRes] = await Promise.all([
    ingestBlizzardHouseSnapshot({
      rulesetId,
      houseId,
      region,
      force,
      enrichUnknownItems: true,
      seedHistoryIfFirstRun: true,
    }),
    ingestBlizzardHouseSnapshot({
      rulesetId,
      houseId: 113,
      region,
      force,
      enrichUnknownItems: false,
      seedHistoryIfFirstRun: false,
    }).catch((err) => {
      console.warn("[ForeverCloudPoller] Aviso ingesta Horda #113:", err);
      return null;
    }),
    ingestBlizzardHouseSnapshot({
      rulesetId,
      houseId: 116,
      region,
      force,
      enrichUnknownItems: false,
      seedHistoryIfFirstRun: false,
    }).catch((err) => {
      console.warn("[ForeverCloudPoller] Aviso ingesta Goblins #116:", err);
      return null;
    }),
  ]);

  if (res.notModified && (!hordeRes || hordeRes.notModified) && (!goblinRes || goblinRes.notModified)) {
    console.log(
      `[ForeverCloudPoller] Houses #${houseId}, #113 y #116 sin cambios (HTTP 304 / Last-Modified: ${res.lastModifiedHeader}). Respetando límites de Blizzard.`
    );
  } else {
    console.log(
      `[ForeverCloudPoller] 3 Casas de Subastas procesadas con éxito (${
        Date.now() - startTime
      }ms):`
    );
    console.log(`  - Alianza (#${houseId}): ${res.aggregatedItemsCount.toLocaleString()} ítems (${res.rawEquipmentAuctions.toLocaleString()} equip + ${res.rawCommodityAuctions.toLocaleString()} comm)`);
    if (hordeRes) {
      console.log(`  - Horda (#113)   : ${hordeRes.aggregatedItemsCount.toLocaleString()} ítems (${hordeRes.rawEquipmentAuctions.toLocaleString()} equip + ${hordeRes.rawCommodityAuctions.toLocaleString()} comm)`);
    }
    if (goblinRes) {
      console.log(`  - Goblins (#116) : ${goblinRes.aggregatedItemsCount.toLocaleString()} ítems (${goblinRes.rawEquipmentAuctions.toLocaleString()} equip + ${goblinRes.rawCommodityAuctions.toLocaleString()} comm)`);
    }
    console.log(`  - Last-Modified Blizzard : ${res.lastModifiedHeader}`);

    // Actualizar automáticamente ForeverMarketData.lua del Addon con las 3 subastas
    const addonDir = path.join(process.cwd(), "addon", "ForeverMarketAudit");
    if (fs.existsSync(addonDir)) {
      const luaData = generateForeverMarketDataLua(houseId);
      fs.writeFileSync(
        path.join(addonDir, "ForeverMarketData.lua"),
        luaData,
        "utf-8"
      );
      console.log(
        `  - ForeverMarketData.lua  : Actualizado con Alianza + Horda + Goblins`
      );
    }
  }
}

async function main() {
  const isOnce = process.argv.includes("--once");
  const isForce = process.argv.includes("--force");

  await runPollCycle(isForce);

  if (isOnce) {
    process.exit(0);
  }

  const intervalMs = 60 * 60 * 1000; // Cada 1 hora
  console.log(
    `[ForeverCloudPoller] Worker 24/7 activo. Próxima verificación en 60 minutos...`
  );
  setInterval(() => {
    runPollCycle(false).catch((err) =>
      console.error("[ForeverCloudPoller] Error en ciclo horario:", err)
    );
  }, intervalMs);
}

main().catch((err) => {
  console.error("[ForeverCloudPoller] Error fatal:", err);
  process.exit(1);
});
