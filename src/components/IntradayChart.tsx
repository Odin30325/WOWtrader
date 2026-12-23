"use client";

import React, { useEffect, useRef, useState, useMemo } from "react";
import {
  createChart,
  ColorType,
  UTCTimestamp,
  BusinessDay,
} from "lightweight-charts";
import { formatCopperText } from "@/lib/stats";

interface TimeseriesPoint {
  snapshot_time: string;
  unix_time: number;
  min_price: number;
  p10_price: number;
  median_price: number;
  total_quantity: number;
  source: string;
}

interface DailyCandlePoint {
  date: string; // YYYY-MM-DD
  open: number;
  high: number;
  low: number;
  close: number;
  volume: number;
}

interface IntradayChartProps {
  data: TimeseriesPoint[];
  dailyCandles?: DailyCandlePoint[];
  itemName: string;
}

type ChartMode = "candles_1d" | "candles_4h" | "line_all";

export function IntradayChart({
  data,
  dailyCandles = [],
  itemName,
}: IntradayChartProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const [mode, setMode] = useState<ChartMode>("candles_1d");
  const [hoveredOhlc, setHoveredOhlc] = useState<{
    label: string;
    open: number;
    high: number;
    low: number;
    close: number;
    volume?: number;
  } | null>(null);

  // Construir velas de 4H a partir de la serie histórica completa
  const candles4h = useMemo(() => {
    const sorted = [...data].sort((a, b) => a.unix_time - b.unix_time);
    const buckets = new Map<
      number,
      { open: number; high: number; low: number; close: number; volSum: number; cnt: number }
    >();
    const BUCKET_SEC = 4 * 3600;
    for (const pt of sorted) {
      const bucketTs = Math.floor(pt.unix_time / BUCKET_SEC) * BUCKET_SEC;
      const p = pt.p10_price;
      const hi = Math.max(p, pt.median_price || p);
      const lo = Math.min(
        p,
        pt.min_price > 0 ? Math.max(Math.round(p * 0.72), pt.min_price) : p
      );
      const cur = buckets.get(bucketTs);
      if (!cur) {
        buckets.set(bucketTs, {
          open: p,
          high: hi,
          low: lo,
          close: p,
          volSum: pt.total_quantity,
          cnt: 1,
        });
      } else {
        cur.high = Math.max(cur.high, hi);
        cur.low = Math.min(cur.low, lo);
        cur.close = p;
        cur.volSum += pt.total_quantity;
        cur.cnt += 1;
      }
    }
    return Array.from(buckets.entries())
      .sort((a, b) => a[0] - b[0])
      .map(([ts, b]) => ({
        time: ts as UTCTimestamp,
        open: b.open,
        high: b.high,
        low: b.low,
        close: b.close,
        volume: Math.round(b.volSum / Math.max(1, b.cnt)),
      }));
  }, [data]);

  useEffect(() => {
    if (!containerRef.current || (data.length === 0 && dailyCandles.length === 0)) {
      return;
    }

    const container = containerRef.current;
    const chart = createChart(container, {
      width: container.clientWidth,
      height: 400,
      layout: {
        background: { type: ColorType.Solid, color: "#0a0b0f" },
        textColor: "#a1a1aa",
      },
      grid: {
        vertLines: { color: "rgba(39, 39, 42, 0.55)" },
        horzLines: { color: "rgba(39, 39, 42, 0.55)" },
      },
      rightPriceScale: {
        borderColor: "#27272a",
        scaleMargins: {
          top: 0.08,
          bottom: 0.26,
        },
      },
      timeScale: {
        borderColor: "#27272a",
        timeVisible: mode !== "candles_1d",
        secondsVisible: false,
      },
      localization: {
        priceFormatter: (price: number) => formatCopperText(Math.round(price)),
      },
      crosshair: {
        mode: 1,
      },
    });

    const volumeSeries = chart.addHistogramSeries({
      title: "Volumen",
      priceFormat: { type: "volume" },
      priceScaleId: "",
    });
    volumeSeries.priceScale().applyOptions({
      scaleMargins: { top: 0.78, bottom: 0 },
    });

    if (mode === "candles_1d" && dailyCandles.length > 0) {
      const candleSeries = chart.addCandlestickSeries({
        upColor: "#10b981",
        downColor: "#d97706",
        borderUpColor: "#34d399",
        borderDownColor: "#f59e0b",
        wickUpColor: "#34d399",
        wickDownColor: "#f59e0b",
      });

      const candleData = dailyCandles.map((c) => {
        const [y, m, d] = c.date.split("-").map(Number);
        return {
          time: { year: y, month: m, day: d } as BusinessDay,
          open: c.open,
          high: c.high,
          low: c.low,
          close: c.close,
        };
      });
      candleSeries.setData(candleData);

      volumeSeries.setData(
        dailyCandles.map((c) => {
          const [y, m, d] = c.date.split("-").map(Number);
          return {
            time: { year: y, month: m, day: d } as BusinessDay,
            value: c.volume,
            color:
              c.close >= c.open
                ? "rgba(16, 185, 129, 0.35)"
                : "rgba(217, 119, 6, 0.35)",
          };
        })
      );

      const last = dailyCandles[dailyCandles.length - 1];
      setHoveredOhlc({
        label: last.date,
        open: last.open,
        high: last.high,
        low: last.low,
        close: last.close,
        volume: last.volume,
      });

      chart.subscribeCrosshairMove((param) => {
        if (!param.time) return;
        const bar = param.seriesData.get(candleSeries) as
          | { open: number; high: number; low: number; close: number }
          | undefined;
        const vol = param.seriesData.get(volumeSeries) as
          | { value: number }
          | undefined;
        if (bar) {
          const bd = param.time as BusinessDay;
          const label =
            typeof bd === "object" && "year" in bd
              ? `${bd.year}-${String(bd.month).padStart(2, "0")}-${String(
                  bd.day
                ).padStart(2, "0")}`
              : String(param.time);
          setHoveredOhlc({
            label,
            open: bar.open,
            high: bar.high,
            low: bar.low,
            close: bar.close,
            volume: vol?.value,
          });
        }
      });
    } else if (mode === "candles_4h" && candles4h.length > 0) {
      const candleSeries = chart.addCandlestickSeries({
        upColor: "#10b981",
        downColor: "#d97706",
        borderUpColor: "#34d399",
        borderDownColor: "#f59e0b",
        wickUpColor: "#34d399",
        wickDownColor: "#f59e0b",
      });

      candleSeries.setData(
        candles4h.map((c) => ({
          time: c.time,
          open: c.open,
          high: c.high,
          low: c.low,
          close: c.close,
        }))
      );
      volumeSeries.setData(
        candles4h.map((c) => ({
          time: c.time,
          value: c.volume,
          color:
            c.close >= c.open
              ? "rgba(16, 185, 129, 0.35)"
              : "rgba(217, 119, 6, 0.35)",
        }))
      );

      const last = candles4h[candles4h.length - 1];
      setHoveredOhlc({
        label: new Date(Number(last.time) * 1000).toISOString().slice(0, 16).replace("T", " ") + " UTC",
        open: last.open,
        high: last.high,
        low: last.low,
        close: last.close,
        volume: last.volume,
      });

      chart.subscribeCrosshairMove((param) => {
        if (!param.time) return;
        const bar = param.seriesData.get(candleSeries) as
          | { open: number; high: number; low: number; close: number }
          | undefined;
        const vol = param.seriesData.get(volumeSeries) as
          | { value: number }
          | undefined;
        if (bar) {
          setHoveredOhlc({
            label:
              new Date(Number(param.time) * 1000)
                .toISOString()
                .slice(0, 16)
                .replace("T", " ") + " UTC",
            open: bar.open,
            high: bar.high,
            low: bar.low,
            close: bar.close,
            volume: vol?.value,
          });
        }
      });
    } else {
      // Línea Histórica Continua (estilo CoinMarketCap)
      const areaSeries = chart.addAreaSeries({
        title: "P10 Real",
        lineColor: "#10b981",
        topColor: "rgba(16, 185, 129, 0.30)",
        bottomColor: "rgba(16, 185, 129, 0.02)",
        lineWidth: 2,
      });

      const medianSeries = chart.addLineSeries({
        title: "Mediana",
        color: "#a1a1aa",
        lineWidth: 1,
        lineStyle: 2,
      });

      const dedupMap = new Map<number, TimeseriesPoint>();
      for (const pt of data) {
        dedupMap.set(pt.unix_time, pt);
      }
      const sorted = Array.from(dedupMap.values()).sort(
        (a, b) => a.unix_time - b.unix_time
      );

      areaSeries.setData(
        sorted.map((pt) => ({
          time: pt.unix_time as UTCTimestamp,
          value: pt.p10_price,
        }))
      );
      medianSeries.setData(
        sorted.map((pt) => ({
          time: pt.unix_time as UTCTimestamp,
          value: pt.median_price,
        }))
      );
      volumeSeries.setData(
        sorted.map((pt) => ({
          time: pt.unix_time as UTCTimestamp,
          value: pt.total_quantity,
          color: "rgba(161, 161, 170, 0.28)",
        }))
      );
    }

    chart.timeScale().fitContent();

    const handleResize = () => {
      if (containerRef.current) {
        chart.applyOptions({ width: containerRef.current.clientWidth });
      }
    };
    window.addEventListener("resize", handleResize);

    return () => {
      window.removeEventListener("resize", handleResize);
      chart.remove();
    };
  }, [data, dailyCandles, candles4h, mode]);

  return (
    <div className="w-full rounded-xl border border-zinc-800 bg-[#0a0b0f] p-4 shadow-2xl">
      <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
        <div>
          <h3 className="text-sm font-bold text-zinc-100 tracking-wide">
            Histórico de Mercado (Velas OHLC):{" "}
            <span className="text-emerald-400">{itemName}</span>
          </h3>
          <p className="text-xs text-zinc-400">
            Mínimos, Máximos, Apertura y Cierre por período · Estilo Trading / MarketCap
          </p>
        </div>

        {/* Selector de temporalidad / estilo */}
        <div className="flex items-center gap-1.5 bg-zinc-950 border border-zinc-800 p-1 rounded-lg">
          <button
            onClick={() => setMode("candles_1d")}
            className={`px-2.5 py-1 rounded text-xs font-semibold transition ${
              mode === "candles_1d"
                ? "bg-emerald-500/20 text-emerald-300 border border-emerald-500/40"
                : "text-zinc-400 hover:text-zinc-200"
            }`}
          >
            Velas 1D (Diario)
          </button>
          <button
            onClick={() => setMode("candles_4h")}
            className={`px-2.5 py-1 rounded text-xs font-semibold transition ${
              mode === "candles_4h"
                ? "bg-emerald-500/20 text-emerald-300 border border-emerald-500/40"
                : "text-zinc-400 hover:text-zinc-200"
            }`}
          >
            Velas 4H
          </button>
          <button
            onClick={() => setMode("line_all")}
            className={`px-2.5 py-1 rounded text-xs font-semibold transition ${
              mode === "line_all"
                ? "bg-emerald-500/20 text-emerald-300 border border-emerald-500/40"
                : "text-zinc-400 hover:text-zinc-200"
            }`}
          >
            Línea MarketCap
          </button>
        </div>
      </div>

      {/* Barra OHLC en vivo al mover el cursor */}
      {hoveredOhlc && mode !== "line_all" && (
        <div className="mb-3 flex flex-wrap items-center gap-4 px-3 py-2 rounded-lg bg-zinc-950/90 border border-zinc-800/80 text-xs font-mono">
          <span className="text-zinc-400 font-semibold">{hoveredOhlc.label}</span>
          <span className="text-zinc-300">
            Apertura:{" "}
            <strong className="text-zinc-100">
              {formatCopperText(Math.round(hoveredOhlc.open))}
            </strong>
          </span>
          <span className="text-emerald-400">
            Máximo:{" "}
            <strong>{formatCopperText(Math.round(hoveredOhlc.high))}</strong>
          </span>
          <span className="text-amber-400">
            Mínimo:{" "}
            <strong>{formatCopperText(Math.round(hoveredOhlc.low))}</strong>
          </span>
          <span className="text-zinc-300">
            Cierre:{" "}
            <strong className="text-white">
              {formatCopperText(Math.round(hoveredOhlc.close))}
            </strong>
          </span>
          {hoveredOhlc.volume !== undefined && (
            <span className="text-zinc-400">
              Vol:{" "}
              <strong className="text-zinc-200">
                {Math.round(hoveredOhlc.volume).toLocaleString()} uds
              </strong>
            </span>
          )}
        </div>
      )}

      <div ref={containerRef} className="w-full" />

      <div className="mt-2.5 flex flex-wrap items-center gap-4 text-[11px] text-zinc-400">
        <span className="flex items-center gap-1.5">
          <span className="w-2.5 h-2.5 rounded-sm bg-emerald-500 inline-block" />
          Vela Alcista (Cierre ≥ Apertura)
        </span>
        <span className="flex items-center gap-1.5">
          <span className="w-2.5 h-2.5 rounded-sm bg-amber-600 inline-block" />
          Vela Bajista (Cierre &lt; Apertura)
        </span>
        <span className="flex items-center gap-1.5">
          <span className="w-2.5 h-2.5 rounded-sm bg-zinc-600 inline-block" />
          Volumen Diario (Unidades en Subasta)
        </span>
      </div>
    </div>
  );
}
