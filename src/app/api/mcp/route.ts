import { NextRequest, NextResponse } from "next/server";
import {
  getArbitrageRadar,
  getItemIntradayDetail,
  getMarketOverviewStats,
  getProfessionsLab,
} from "@/lib/db";
import { ingestBlizzardHouseSnapshot } from "@/lib/ingester";
import { formatCopperText } from "@/lib/stats";
import { ALL_PROFESSIONS } from "@/lib/forever-catalog";

export const dynamic = "force-dynamic";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "Content-Type, Accept, Mcp-Session-Id, MCP-Protocol-Version",
};

const SERVER_INFO = {
  name: "mad-city-wowtrader-mcp",
  version: "1.0.0",
};

const MCP_TOOLS = [
  {
    name: "search_market_items",
    description:
      "Busca objetos, materiales, armas, armaduras o cajones en World of Warcraft: Forever y compara sus precios P10 reales en las 3 Casas de Subastas: Alianza (#110), Horda (#113) y Goblins/Aguasnegras (#116), indicando si conviene vender en Goblins tras el 15% de comisión.",
    inputSchema: {
      type: "object",
      properties: {
        query: {
          type: "string",
          description:
            "Nombre (o parte del nombre en español) o ID numérico del objeto. Ej: 'barra de mitril', 'loto negro', 'cajón', '2770'.",
        },
        category: {
          type: "string",
          description:
            "Categoría opcional: Todas, Minería, Herboristería, Ingeniería, Alquimia y Pociones, Cocina y Pesca, Sastrería y Peletería, Encantamiento, Armas, Armaduras, Bolsas y Contenedores, Cajones Forever.",
        },
        house_id: {
          type: "number",
          description:
            "Casa base del jugador: 110 (Alianza, default), 113 (Horda) o 116 (Goblins).",
        },
        limit: {
          type: "number",
          description: "Máximo de resultados (1 a 25, default 10).",
        },
      },
    },
  },
  {
    name: "get_goblin_opportunities",
    description:
      "Obtiene las mejores oportunidades activas de arbitraje comprando en tu facción (Alianza #110 o Horda #113) y vendiendo en la Casa de Subastas Neutral de los Goblins (#116), descontando automáticamente la comisión del 15% de los Goblins.",
    inputSchema: {
      type: "object",
      properties: {
        faction_house_id: {
          type: "number",
          description: "110 para Alianza (default) o 113 para Horda.",
        },
        category: {
          type: "string",
          description: "Categoría opcional (default 'Todas').",
        },
        min_stock: {
          type: "number",
          description: "Stock mínimo en tu facción (default 5).",
        },
        limit: {
          type: "number",
          description: "Cantidad de oportunidades a listar (1 a 25, default 10).",
        },
      },
    },
  },
  {
    name: "analyze_crafting_recipes",
    description:
      "Analiza las 2,310 recetas oficiales de las 12 profesiones de WoW: Forever. Calcula el costo de materiales en la casa seleccionada (sin mezclar precios), compara la venta neta en las 3 casas (Alianza -5%, Horda -5%, Goblins -15%), y muestra ROI %, flujo de ventas (uds/h y uds/día) y materiales requeridos.",
    inputSchema: {
      type: "object",
      properties: {
        profession: {
          type: "string",
          description: `Profesión a filtrar: Todas, ${ALL_PROFESSIONS.join(", ")}.`,
        },
        query: {
          type: "string",
          description:
            "Texto para buscar por nombre de receta o material. Ej: 'C-GUR', 'tornillos de cobre', 'frasco', 'bolsa'.",
        },
        house_id: {
          type: "number",
          description:
            "Casa donde compras los materiales: 110 (Alianza, default), 113 (Horda) o 116 (Goblins).",
        },
        sort_by: {
          type: "string",
          enum: ["opportunity", "sales_flow", "roi", "hourly_profit", "net_profit"],
          description:
            "Criterio de ordenamiento: opportunity (Mejor ROI + Flujo, default), sales_flow (Mayor flujo uds/día), roi (Mayor ROI %), hourly_profit (Mayor ganancia/hora), net_profit (Mayor ganancia por crafteo).",
        },
        only_profitable: {
          type: "boolean",
          description: "Si es true, solo devuelve recetas con ganancia positiva hoy (default true).",
        },
        only_fast_sales: {
          type: "boolean",
          description: "Si es true, solo devuelve crafteos de Venta Rápida (>= 20 uds/día).",
        },
        limit: {
          type: "number",
          description: "Máximo de recetas a devolver (1 a 20, default 10).",
        },
      },
    },
  },
  {
    name: "get_item_price_history",
    description:
      "Obtiene el histórico de precios en formato Velas Diarias OHLC (Apertura, Mínimo, Máximo, Cierre y Volumen) y la comparativa actual en Alianza, Horda y Goblins para un objeto específico.",
    inputSchema: {
      type: "object",
      properties: {
        item_id: {
          type: "number",
          description: "ID numérico del objeto en WoW: Forever (opcional si das item_name).",
        },
        item_name: {
          type: "string",
          description: "Nombre del objeto en español (ej. 'Loto negro', 'Barra de cobre').",
        },
        house_id: {
          type: "number",
          description: "Casa base: 110 (Alianza, default), 113 (Horda) o 116 (Goblins).",
        },
      },
    },
  },
  {
    name: "compare_crate_options",
    description:
      "Compara cuánto cuesta llenar un Cajón Arrebatado (Waylaid Supplies) con distintas opciones de materiales usando los precios P10 reales de la subasta, ordenando de la opción más barata a la más cara y calculando el ahorro.",
    inputSchema: {
      type: "object",
      properties: {
        house_id: {
          type: "number",
          description: "Casa de subastas donde comprarás los materiales: 110 (Alianza, default) o 113 (Horda).",
        },
        options: {
          type: "array",
          description:
            "Lista de posibles productos que llenan el cajón. Ej: [{ name: 'Hojasueño', qty: 20 }, { name: 'Flor de plaga', qty: 20 }].",
          items: {
            type: "object",
            properties: {
              name: { type: "string" },
              qty: { type: "number" },
            },
            required: ["name", "qty"],
          },
        },
      },
      required: ["options"],
    },
  },
];

async function ensureAllHousesHydrated() {
  const o110 = getMarketOverviewStats(110);
  const o113 = getMarketOverviewStats(113);
  const o116 = getMarketOverviewStats(116);
  if (
    (o110.total_snapshots === 0 ||
      o113.total_snapshots === 0 ||
      o116.total_snapshots === 0) &&
    process.env.BLIZZARD_CLIENT_ID
  ) {
    const rulesetId = Number(process.env.DEFAULT_RULESET_ID || 1);
    await Promise.all([
      o110.total_snapshots === 0
        ? ingestBlizzardHouseSnapshot({
            houseId: 110,
            rulesetId,
            force: true,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: true,
          }).catch(() => null)
        : Promise.resolve(null),
      o113.total_snapshots === 0
        ? ingestBlizzardHouseSnapshot({
            houseId: 113,
            rulesetId,
            force: true,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: false,
          }).catch(() => null)
        : Promise.resolve(null),
      o116.total_snapshots === 0
        ? ingestBlizzardHouseSnapshot({
            houseId: 116,
            rulesetId,
            force: true,
            enrichUnknownItems: false,
            seedHistoryIfFirstRun: false,
          }).catch(() => null)
        : Promise.resolve(null),
    ]);
  }
}

async function executeTool(name: string, args: Record<string, unknown>) {
  await ensureAllHousesHydrated();

  if (name === "search_market_items") {
    const query = String(args.query || "").trim();
    const category = String(args.category || "Todas");
    const houseId = Number(args.house_id || 110);
    const limit = Math.min(25, Math.max(1, Number(args.limit || 10)));

    const rows = getArbitrageRadar({
      houseId,
      minLiquidity: 1,
      category,
      search: query,
      limit,
    });

    const formatted = rows.map((r) => ({
      item_id: r.item_id,
      name: r.name_es,
      category: r.category,
      alliance_p10: r.alliance_p10 > 0 ? formatCopperText(r.alliance_p10) : "Sin ofertas",
      alliance_stock: r.alliance_qty,
      horde_p10: r.horde_p10 > 0 ? formatCopperText(r.horde_p10) : "Sin ofertas",
      horde_stock: r.horde_qty,
      goblins_p10: r.goblin_p10 > 0 ? formatCopperText(r.goblin_p10) : "Vacío",
      goblins_stock: r.goblin_qty,
      goblins_net_after_15pct_cut:
        r.goblin_net_after_cut > 0 ? formatCopperText(r.goblin_net_after_cut) : "N/A",
      goblin_profit:
        r.goblin_p10 > 0 ? formatCopperText(r.goblin_profit_copper) : "N/A",
      goblin_roi_pct: r.goblin_roi_pct,
      verdict:
        r.goblin_verdict === "sell_goblins"
          ? "CONVIENE VENDER EN GOBLINS"
          : r.goblin_verdict === "empty_goblins"
          ? "MERCADO GOBLIN VACÍO (Puedes fijar precio)"
          : "Mejor vender en tu facción",
    }));

    return {
      source: "MAD CITY Trade Terminal (WoW: Forever)",
      base_house_id: houseId,
      total_returned: formatted.length,
      items: formatted,
    };
  }

  if (name === "get_goblin_opportunities") {
    const houseId = Number(args.faction_house_id || 110);
    const category = String(args.category || "Todas");
    const minStock = Math.max(1, Number(args.min_stock || 5));
    const limit = Math.min(25, Math.max(1, Number(args.limit || 10)));

    const rows = getArbitrageRadar({
      houseId,
      minLiquidity: minStock,
      category,
      search: "",
      limit: 500,
    })
      .filter((r) => r.goblin_verdict === "sell_goblins" && r.goblin_profit_copper > 0)
      .slice(0, limit);

    return {
      faction_buy_house: houseId === 113 ? "Horda (#113)" : "Alianza (#110)",
      sell_house: "Goblins / Aguasnegras (#116) — Comisión 15% ya descontada",
      opportunities_count: rows.length,
      opportunities: rows.map((r) => ({
        item_id: r.item_id,
        name: r.name_es,
        category: r.category,
        buy_p10: formatCopperText(houseId === 113 ? r.horde_p10 : r.alliance_p10),
        buy_stock: houseId === 113 ? r.horde_qty : r.alliance_qty,
        goblins_p10: formatCopperText(r.goblin_p10),
        goblins_net_after_15pct: formatCopperText(r.goblin_net_after_cut),
        net_profit_per_unit: formatCopperText(r.goblin_profit_copper),
        roi_pct: r.goblin_roi_pct,
        goblins_stock: r.goblin_qty,
      })),
    };
  }

  if (name === "analyze_crafting_recipes") {
    const profession = String(args.profession || "Todas").trim();
    const query = String(args.query || "").trim().toLowerCase();
    const houseId = Number(args.house_id || 110);
    const sortBy = String(args.sort_by || "opportunity");
    const onlyProfitable = args.only_profitable !== false;
    const onlyFastSales = Boolean(args.only_fast_sales);
    const limit = Math.min(20, Math.max(1, Number(args.limit || 10)));

    let recipes = getProfessionsLab(houseId).filter((r) => {
      if (
        profession !== "Todas" &&
        r.profession.toLowerCase() !== profession.toLowerCase()
      ) {
        return false;
      }
      if (onlyProfitable && !r.is_profitable) return false;
      if (onlyFastSales && r.sales_velocity_tier !== "fast") return false;
      if (!r.has_all_prices && !query) return false;
      if (query) {
        const match =
          r.name_es.toLowerCase().includes(query) ||
          r.output_name_es.toLowerCase().includes(query) ||
          r.reagents.some((rg) => rg.name_es.toLowerCase().includes(query));
        if (!match) return false;
      }
      return true;
    });

    recipes.sort((a, b) => {
      if (sortBy === "sales_flow") return b.est_sold_per_day - a.est_sold_per_day;
      if (sortBy === "roi") return b.net_roi_pct - a.net_roi_pct;
      if (sortBy === "hourly_profit")
        return b.est_hourly_profit_copper - a.est_hourly_profit_copper;
      if (sortBy === "net_profit") return b.net_profit_copper - a.net_profit_copper;
      return b.opportunity_score - a.opportunity_score;
    });

    recipes = recipes.slice(0, limit);

    return {
      material_buy_house:
        houseId === 113
          ? "Horda (#113)"
          : houseId === 116
          ? "Goblins (#116)"
          : "Alianza (#110)",
      profession_filter: profession,
      sort_by: sortBy,
      recipes_returned: recipes.length,
      recipes: recipes.map((r) => ({
        recipe_id: r.recipe_id,
        name: r.name_es,
        profession: r.profession,
        forever_exclusive: r.is_forever_exclusive,
        produces_qty: r.output_quantity,
        craft_cost: formatCopperText(r.total_craft_cost),
        reagents: r.reagents.map((rg) => ({
          name: rg.name_es,
          qty: rg.count,
          subtotal: formatCopperText(rg.subtotal_p10),
          source: rg.price_source === "vendor_npc" ? "Vendedor NPC" : "Subasta P10",
        })),
        sales_flow: {
          velocity:
            r.sales_velocity_tier === "fast"
              ? "Venta Rápida"
              : r.sales_velocity_tier === "medium"
              ? "Flujo Medio"
              : "Venta Lenta",
          est_sold_per_hour: r.est_sold_per_hour,
          est_sold_per_day: r.est_sold_per_day,
        },
        sell_comparison_3_houses: {
          alliance_net_minus_5pct:
            r.alliance_net_sale > 0 ? formatCopperText(r.alliance_net_sale) : "Sin AH",
          alliance_profit:
            r.alliance_net_sale > 0 ? formatCopperText(r.alliance_profit) : "N/A",
          horde_net_minus_5pct:
            r.horde_net_sale > 0 ? formatCopperText(r.horde_net_sale) : "Sin AH",
          horde_profit:
            r.horde_net_sale > 0 ? formatCopperText(r.horde_profit) : "N/A",
          goblins_net_minus_15pct:
            r.goblin_net_sale > 0 ? formatCopperText(r.goblin_net_sale) : "Vacío",
          goblins_profit:
            r.goblin_net_sale > 0 ? formatCopperText(r.goblin_profit) : "N/A",
          best_sell_house: r.best_sell_house,
        },
        base_house_net_profit: formatCopperText(r.net_profit_copper),
        base_house_roi_pct: r.net_roi_pct,
      })),
    };
  }

  if (name === "get_item_price_history") {
    const houseId = Number(args.house_id || 110);
    let itemId = Number(args.item_id || 0);
    const itemName = String(args.item_name || "").trim();

    if (!itemId && itemName) {
      const found = getArbitrageRadar({
        houseId,
        minLiquidity: 1,
        category: "Todas",
        search: itemName,
        limit: 1,
      });
      if (found.length > 0) {
        itemId = found[0].item_id;
      }
    }

    if (!itemId) {
      return { error: "No se encontró el objeto especificado. Indica item_id o item_name." };
    }

    const detail = getItemIntradayDetail(houseId, itemId);
    if (!detail) {
      return { error: `No hay datos históricos para el item_id ${itemId}.` };
    }

    return {
      item_id: detail.item.item_id,
      name: detail.item.name_es,
      category: detail.item.category,
      current_3_houses: {
        alliance_p10: formatCopperText(detail.item.alliance_p10),
        alliance_stock: detail.item.alliance_qty,
        horde_p10: formatCopperText(detail.item.horde_p10),
        horde_stock: detail.item.horde_qty,
        goblins_p10: formatCopperText(detail.item.goblin_p10),
        goblins_net_minus_15pct: formatCopperText(detail.item.goblin_net_after_cut),
        goblins_stock: detail.item.goblin_qty,
        goblin_verdict: detail.item.goblin_verdict,
      },
      historical_range: {
        min_p10: formatCopperText(detail.item.historical_min_p10),
        max_p10: formatCopperText(detail.item.historical_max_p10),
      },
      daily_ohlc_candles: detail.dailyCandles.slice(-14).map((c) => ({
        date: c.date,
        open: formatCopperText(c.open),
        high: formatCopperText(c.high),
        low: formatCopperText(c.low),
        close: formatCopperText(c.close),
        avg_volume: c.volume,
      })),
    };
  }

  if (name === "compare_crate_options") {
    const houseId = Number(args.house_id || 110);
    const options = Array.isArray(args.options)
      ? (args.options as Array<{ name: string; qty: number }>)
      : [];

    const evaluated = options.map((opt) => {
      const q = String(opt.name || "").trim();
      const qty = Math.max(1, Number(opt.qty || 1));
      const matches = getArbitrageRadar({
        houseId,
        minLiquidity: 1,
        category: "Todas",
        search: q,
        limit: 3,
      });
      const best = matches[0];
      const unitP10 = best ? best.current_p10_price : 0;
      const total = unitP10 * qty;
      return {
        requested_name: q,
        matched_item: best ? best.name_es : "No encontrado",
        qty,
        unit_p10_copper: unitP10,
        unit_p10: unitP10 > 0 ? formatCopperText(unitP10) : "Sin precio",
        total_cost_copper: total,
        total_cost: total > 0 ? formatCopperText(total) : "Sin precio",
        stock: best ? best.total_quantity : 0,
      };
    });

    evaluated.sort((a, b) => {
      if ((a.total_cost_copper > 0) !== (b.total_cost_copper > 0)) {
        return a.total_cost_copper > 0 ? -1 : 1;
      }
      return a.total_cost_copper - b.total_cost_copper;
    });

    const priced = evaluated.filter((e) => e.total_cost_copper > 0);
    const savings =
      priced.length >= 2
        ? priced[priced.length - 1].total_cost_copper - priced[0].total_cost_copper
        : 0;

    return {
      house_id: houseId,
      best_option: priced[0]
        ? `${priced[0].qty}x ${priced[0].matched_item} (${priced[0].total_cost})`
        : "Sin opciones con precio",
      savings_vs_most_expensive: savings > 0 ? formatCopperText(savings) : "0c",
      breakdown: evaluated.map(({ unit_p10_copper: _u, total_cost_copper: _t, ...rest }) => rest),
    };
  }

  throw new Error(`Herramienta MCP desconocida: ${name}`);
}

export async function OPTIONS() {
  return new NextResponse(null, { status: 204, headers: CORS_HEADERS });
}

export async function GET() {
  return NextResponse.json(
    {
      name: SERVER_INFO.name,
      version: SERVER_INFO.version,
      protocol: "Model Context Protocol (JSON-RPC 2.0 over HTTP)",
      endpoint: "https://wowtrader.netlify.app/api/mcp",
      tools: MCP_TOOLS.map((t) => ({ name: t.name, description: t.description })),
      usage: {
        mcpServers: {
          "mad-city-wowtrader": {
            url: "https://wowtrader.netlify.app/api/mcp",
          },
        },
      },
    },
    { status: 200, headers: CORS_HEADERS }
  );
}

export async function POST(req: NextRequest) {
  try {
    const body = (await req.json()) as {
      jsonrpc?: string;
      id?: string | number | null;
      method?: string;
      params?: Record<string, unknown>;
    };

    const id = body.id ?? null;
    const method = body.method || "";
    const params = body.params || {};

    // Notificaciones JSON-RPC sin id
    if (method === "notifications/initialized" || method.startsWith("notifications/")) {
      return new NextResponse(null, { status: 202, headers: CORS_HEADERS });
    }

    if (method === "ping") {
      return NextResponse.json(
        { jsonrpc: "2.0", id, result: {} },
        { status: 200, headers: CORS_HEADERS }
      );
    }

    if (method === "initialize") {
      const clientVersion =
        typeof params.protocolVersion === "string"
          ? params.protocolVersion
          : "2024-11-05";
      return NextResponse.json(
        {
          jsonrpc: "2.0",
          id,
          result: {
            protocolVersion: clientVersion,
            capabilities: {
              tools: { listChanged: false },
            },
            serverInfo: SERVER_INFO,
          },
        },
        { status: 200, headers: CORS_HEADERS }
      );
    }

    if (method === "tools/list") {
      return NextResponse.json(
        {
          jsonrpc: "2.0",
          id,
          result: {
            tools: MCP_TOOLS,
          },
        },
        { status: 200, headers: CORS_HEADERS }
      );
    }

    if (method === "tools/call") {
      const toolName = String(params.name || "");
      const toolArgs = (params.arguments as Record<string, unknown>) || {};
      const data = await executeTool(toolName, toolArgs);
      return NextResponse.json(
        {
          jsonrpc: "2.0",
          id,
          result: {
            content: [
              {
                type: "text",
                text: JSON.stringify(data, null, 2),
              },
            ],
            isError: false,
          },
        },
        { status: 200, headers: CORS_HEADERS }
      );
    }

    return NextResponse.json(
      {
        jsonrpc: "2.0",
        id,
        error: {
          code: -32601,
          message: `Método MCP no soportado: ${method}`,
        },
      },
      { status: 200, headers: CORS_HEADERS }
    );
  } catch (err) {
    return NextResponse.json(
      {
        jsonrpc: "2.0",
        id: null,
        error: {
          code: -32603,
          message: err instanceof Error ? err.message : "Error interno en MCP",
        },
      },
      { status: 500, headers: CORS_HEADERS }
    );
  }
}
