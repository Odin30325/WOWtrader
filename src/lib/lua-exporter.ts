import {
  getArbitrageRadar,
  getCrossFactionPricesMap,
  getMarketOverviewStats,
  getProfessionsLab,
} from "./db";
import { ALL_PROFESSIONS } from "./forever-catalog";

function escapeLuaStr(str: string): string {
  return String(str || "")
    .replace(/\\/g, "\\\\")
    .replace(/"/g, '\\"')
    .replace(/\r?\n/g, " ");
}

/**
 * Estima el flujo de ventas para ítems del Radar de Arbitraje (coherente con getProfessionsLab)
 */
function estimateRadarSalesFlow(row: {
  category: string;
  total_quantity: number;
  num_listings: number;
  current_p10_price: number;
}): { soldH: number; soldD: number; vel: "fast" | "medium" | "slow" } {
  const vol = row.total_quantity || 0;
  const listings = row.num_listings || 0;
  if (vol <= 0 && listings <= 0) {
    return { soldH: 0, soldD: 0, vel: "slow" };
  }

  const avgStack = listings > 0 ? vol / listings : 1;
  const isEquipment =
    (row.category === "Armas" || row.category === "Armaduras") &&
    avgStack <= 1.15;

  let soldD = 0;
  if (isEquipment) {
    const priceFactor =
      row.current_p10_price > 500000
        ? 0.35
        : row.current_p10_price > 100000
        ? 0.55
        : 0.85;
    soldD = Number(
      Math.max(
        0.5,
        (listings * 0.7 + Math.min(vol, 25) * 0.2) * priceFactor
      ).toFixed(1)
    );
  } else {
    soldD = Math.max(1, Math.round(vol * 0.42 + listings * 2.1));
  }

  const soldH = Number(Math.max(0.1, soldD / 24).toFixed(1));
  const vel: "fast" | "medium" | "slow" =
    soldD >= 20 ? "fast" : soldD >= 4 ? "medium" : "slow";

  return { soldH, soldD, vel };
}

/**
 * Genera el archivo ForeverMarketData.lua v2.1 con:
 * 1) Inteligencia horaria, flujo de ventas y comparador de 3 Subastas (Alianza #110, Horda #113, Goblins #116)
 * 2) Todas las recetas oficiales de las 12 profesiones (static-forever-us)
 */
export function generateForeverMarketDataLua(houseId = 110): string {
  const overview = getMarketOverviewStats(houseId);
  const rows = getArbitrageRadar({
    houseId,
    minLiquidity: 1,
    category: "Todas",
    limit: 4000,
  });
  const recipes = getProfessionsLab(houseId);
  const crossFactionMap = getCrossFactionPricesMap(110, 113, 116);

  const nowISO = new Date().toISOString();
  const lines: string[] = [
    "-- =============================================================================",
    "-- ForeverMarketData.lua (v2.1) — Mercado, 3 Subastas (Alianza/Horda/Goblins) y 12 Profesiones",
    "-- Cliente: WoW: Forever 1.60.1 (Interface: 16001)",
    `-- House ID: ${houseId} | Generado: ${nowISO}`,
    "-- =============================================================================",
    "",
    "ForeverMarketData = {",
    `  ["version"] = "2.1.0",`,
    `  ["generatedAt"] = "${nowISO}",`,
    `  ["houseId"] = ${houseId},`,
    `  ["totalItems"] = ${rows.length},`,
    `  ["totalRecipes"] = ${recipes.length},`,
    `  ["lastBlizzardSync"] = "${escapeLuaStr(overview.last_blizzard_sync || nowISO)}",`,
    `  ["professions"] = { ${ALL_PROFESSIONS.map((p) => `"${escapeLuaStr(p)}"`).join(", ")} },`,
    '  ["items"] = {',
  ];

  for (const r of rows) {
    const safeName = escapeLuaStr(r.name_es);
    const safeCat = escapeLuaStr(r.category);
    const flow = estimateRadarSalesFlow(r);
    const cf = crossFactionMap.get(r.item_id) || {
      aP10: houseId === 110 ? r.current_p10_price : 0,
      aQty: houseId === 110 ? r.total_quantity : 0,
      hP10: houseId === 113 ? r.current_p10_price : 0,
      hQty: houseId === 113 ? r.total_quantity : 0,
      gP10: houseId === 116 ? r.current_p10_price : 0,
      gQty: houseId === 116 ? r.total_quantity : 0,
    };
    lines.push(
      `    [${r.item_id}] = { name = "${safeName}", cat = "${safeCat}", min = ${r.current_min_price}, p10 = ${r.current_p10_price}, median = ${r.current_median_price}, qty = ${r.total_quantity}, listings = ${r.num_listings}, valleyH = ${r.valley_hour}, valleyP10 = ${r.valley_p10}, peakH = ${r.peak_hour}, peakP10 = ${r.peak_p10}, netProfit = ${r.net_profit_copper}, roi = ${r.net_roi_pct}, bait = ${r.has_bait_warning ? "true" : "false"}, soldH = ${flow.soldH}, soldD = ${flow.soldD}, vel = "${flow.vel}", aP10 = ${cf.aP10}, aQty = ${cf.aQty}, hP10 = ${cf.hP10}, hQty = ${cf.hQty}, gP10 = ${cf.gP10}, gQty = ${cf.gQty} },`
    );
  }

  lines.push("  },");
  lines.push('  ["recipes"] = {');

  for (const rec of recipes) {
    const safeName = escapeLuaStr(rec.name_es);
    const safeProf = escapeLuaStr(rec.profession);
    const reagentsLua = rec.reagents
      .map(
        (rg) =>
          `{ id = ${rg.item_id}, name = "${escapeLuaStr(rg.name_es)}", qty = ${rg.count}, price = ${rg.unit_p10}, npc = ${rg.price_source === "vendor_npc" ? "true" : "false"} }`
      )
      .join(", ");

    lines.push(
      `    { id = ${rec.recipe_id}, name = "${safeName}", prof = "${safeProf}", forever = ${rec.is_forever_exclusive ? "true" : "false"}, outId = ${rec.output_item_id}, outQty = ${rec.output_quantity}, vol = ${rec.output_market_volume}, listings = ${rec.output_num_listings}, cost = ${rec.total_craft_cost}, sale = ${rec.net_sale_after_ah_cut}, profit = ${rec.net_profit_copper}, roi = ${rec.net_roi_pct}, soldH = ${rec.est_sold_per_hour}, soldD = ${rec.est_sold_per_day}, vel = "${rec.sales_velocity_tier}", hProfit = ${rec.est_hourly_profit_copper}, score = ${rec.opportunity_score}, ok = ${rec.has_all_prices ? "true" : "false"}, reagents = { ${reagentsLua} } },`
    );
  }

  lines.push("  },");
  lines.push("}");
  lines.push("");

  return lines.join("\n");
}
