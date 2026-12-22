import { NextRequest, NextResponse } from "next/server";
import { generateForeverMarketDataLua } from "@/lib/lua-exporter";
import { getMarketOverviewStats } from "@/lib/db";
import { ingestBlizzardHouseSnapshot } from "@/lib/ingester";

export const dynamic = "force-dynamic";

export async function GET(req: NextRequest) {
  const { searchParams } = new URL(req.url);
  const houseId = Number(
    searchParams.get("houseId") || process.env.DEFAULT_HOUSE_ID || 110
  );

  // Si el último corte tiene más de 45 minutos (o el contenedor serverless arrancó en frío),
  // refrescamos automáticamente contra la API de Blizzard antes de generar el .lua
  try {
    const overview = getMarketOverviewStats(houseId);
    const lastSyncMs = overview.last_blizzard_sync
      ? new Date(overview.last_blizzard_sync).getTime()
      : 0;
    const ageMs = Date.now() - lastSyncMs;

    if (!lastSyncMs || ageMs > 45 * 60 * 1000) {
      const rulesetId = Number(process.env.DEFAULT_RULESET_ID || 1);
      await Promise.all([
        ingestBlizzardHouseSnapshot({
          houseId: 110,
          rulesetId,
          force: false,
          enrichUnknownItems: false,
          seedHistoryIfFirstRun: true,
        }).catch(() => null),
        ingestBlizzardHouseSnapshot({
          houseId: 113,
          rulesetId,
          force: false,
          enrichUnknownItems: false,
          seedHistoryIfFirstRun: false,
        }).catch(() => null),
        ingestBlizzardHouseSnapshot({
          houseId: 116,
          rulesetId,
          force: false,
          enrichUnknownItems: false,
          seedHistoryIfFirstRun: false,
        }).catch(() => null),
      ]);
    }
  } catch (err) {
    console.warn("[GET /api/addon/export] Aviso al refrescar Blizzard:", err);
  }

  const luaContent = generateForeverMarketDataLua(houseId);

  return new NextResponse(luaContent, {
    status: 200,
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Content-Disposition": `attachment; filename="ForeverMarketData.lua"`,
      "Cache-Control": "no-store",
    },
  });
}
