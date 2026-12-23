import { NextRequest, NextResponse } from "next/server";
import { ingestBlizzardHouseSnapshot } from "@/lib/ingester";

export async function POST(req: NextRequest) {
  try {
    const body = (await req.json().catch(() => ({}))) as {
      houseId?: number;
      rulesetId?: number;
      force?: boolean;
    };

    const houseId = Number(body.houseId || process.env.DEFAULT_HOUSE_ID || 110);
    const rulesetId = Number(
      body.rulesetId || process.env.DEFAULT_RULESET_ID || 1
    );
    const force = Boolean(body.force);

    const isServerless =
      Boolean(process.env.NETLIFY) ||
      Boolean(process.env.AWS_LAMBDA_FUNCTION_NAME) ||
      Boolean(process.env.VERCEL);

    const [result] = await Promise.all([
      ingestBlizzardHouseSnapshot({
        houseId,
        rulesetId,
        force,
        enrichUnknownItems: !isServerless,
        seedHistoryIfFirstRun: true,
      }),
      houseId !== 110
        ? ingestBlizzardHouseSnapshot({
            houseId: 110,
            rulesetId,
            force,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: false,
          }).catch(() => null)
        : Promise.resolve(null),
      houseId !== 113
        ? ingestBlizzardHouseSnapshot({
            houseId: 113,
            rulesetId,
            force,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: false,
          }).catch(() => null)
        : Promise.resolve(null),
      houseId !== 116
        ? ingestBlizzardHouseSnapshot({
            houseId: 116,
            rulesetId,
            force,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: false,
          }).catch(() => null)
        : Promise.resolve(null),
    ]);

    return NextResponse.json({
      ok: true,
      ...result,
    });
  } catch (err) {
    console.error("[POST /api/ingest/blizzard] Error:", err);
    return NextResponse.json(
      {
        error:
          err instanceof Error
            ? err.message
            : "Error al sincronizar con la API de Blizzard.",
      },
      { status: 500 }
    );
  }
}
