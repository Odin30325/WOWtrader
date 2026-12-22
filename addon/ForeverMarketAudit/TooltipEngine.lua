-- =============================================================================
-- TooltipEngine.lua — Tooltips Inteligentes Configurables en Tiempo Real
-- Muestra precios AH (P10), Flujo de Ventas, Valle/Pico y Crafteos Rentables
-- según las profesiones elegidas en el Menú de Opciones.
-- =============================================================================

local ADDON_NAME, FMA = ...

local function GetShortProfTag(prof)
    local map = {
        ["Ingeniería"] = "Ing",
        ["Minería"] = "Min",
        ["Alquimia"] = "Alq",
        ["Herrería"] = "Her",
        ["Cocina"] = "Coc",
        ["Sastrería"] = "Sas",
        ["Peletería"] = "Pel",
        ["Encantamiento"] = "Enc",
        ["Primeros auxilios"] = "PA",
        ["Pesca"] = "Pes",
        ["Herboristería"] = "Herb",
        ["Desuello"] = "Des",
    }
    return map[prof] or prof
end

local function StripColorCodes(str)
    if not str then return "" end
    local s = str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return s
end

-- Lee las líneas del tooltip de cualquier Cajón Arrebatado / Crate y extrae "- <cantidad> <nombre>"
local function ExtractCrateOptionsFromTooltip(tooltip, tooltipData)
    local rawLines = {}

    -- 1. En WoW moderno (TooltipDataProcessor), data.lines tiene el texto limpio de cada línea
    if tooltipData and tooltipData.lines then
        for i = 1, #tooltipData.lines do
            local line = tooltipData.lines[i]
            if line and line.leftText and line.leftText ~= "" then
                table.insert(rawLines, StripColorCodes(line.leftText))
            end
        end
    end

    -- 2. Fallback leyendo FontStrings directamente del tooltip
    if #rawLines == 0 and tooltip and tooltip.NumLines and tooltip.GetName then
        local ttName = tooltip:GetName()
        if ttName then
            local numLines = tooltip:NumLines() or 0
            for i = 1, numLines do
                local fs = _G[ttName .. "TextLeft" .. i]
                if fs and fs.GetText then
                    local txt = fs:GetText()
                    if txt and txt ~= "" then
                        table.insert(rawLines, StripColorCodes(txt))
                    end
                end
            end
        end
    end

    if #rawLines == 0 then
        return nil
    end

    -- Verificar si es un cajón (título o descripción de llenado)
    local isCrate = false
    for i = 1, #rawLines do
        local low = FMA:NormalizeText(rawLines[i])
        if low:find("cajon", 1, true) or low:find("llena el cajon", 1, true) or low:find("waylaid", 1, true) or low:find("fill the crate", 1, true) then
            isCrate = true
            break
        end
    end

    if not isCrate then
        return nil
    end

    local options = {}
    for i = 1, #rawLines do
        local line = rawLines[i]
        -- Puede venir en una sola línea o con saltos de línea internos (\n)
        for subLine in line:gmatch("[^\r\n]+") do
            local qtyStr, itemName = subLine:match("^%s*%-%s*(%d+)%s+(.+)$")
            if not qtyStr then
                qtyStr, itemName = subLine:match("^%s*•%s*(%d+)%s+(.+)$")
            end
            if qtyStr and itemName then
                local qty = tonumber(qtyStr)
                if qty and qty > 0 then
                    local trimmedName = itemName:gsub("^%s+", ""):gsub("%s+$", "")
                    local matched = FMA:FindItemByPluralName(trimmedName)
                    local unitP10 = 0
                    local displayName = trimmedName
                    local itemID = nil
                    local qtyStock = 0

                    if matched then
                        itemID = matched.itemID
                        displayName = matched.data.name or trimmedName
                        qtyStock = matched.data.qty or 0
                        local localEntry = ForeverMarketAuditDB and ForeverMarketAuditDB.latestItems and ForeverMarketAuditDB.latestItems[itemID]
                        if localEntry and localEntry.p10Price and localEntry.p10Price > 0 then
                            unitP10 = localEntry.p10Price
                        else
                            unitP10 = matched.data.p10 or 0
                        end
                    end

                    table.insert(options, {
                        qty = qty,
                        rawName = trimmedName,
                        displayName = displayName,
                        itemID = itemID,
                        unitP10 = unitP10,
                        totalCost = unitP10 * qty,
                        stock = qtyStock,
                        hasPrice = unitP10 > 0,
                    })
                end
            end
        end
    end

    if #options == 0 then
        return nil
    end

    -- Ordenar de la opción MÁS BARATA (más rentable) a la MÁS CARA
    table.sort(options, function(a, b)
        if a.hasPrice ~= b.hasPrice then
            return a.hasPrice and not b.hasPrice
        end
        return a.totalCost < b.totalCost
    end)

    return options
end

function FMA:AppendMarketTooltip(tooltip, itemID, tooltipData)
    if not tooltip or not itemID or itemID <= 0 then
        return
    end
    if not self.settings then
        self:InitDB()
    end

    local s = self.settings
    local webData = ForeverMarketData and ForeverMarketData.items and ForeverMarketData.items[itemID]
    local localScan = ForeverMarketAuditDB and ForeverMarketAuditDB.latestItems and ForeverMarketAuditDB.latestItems[itemID]
    local outputRecipes = self.recipesByOutput and self.recipesByOutput[itemID]
    local reagentRecipes = self.recipesByReagent and self.recipesByReagent[itemID]

    -- Detectar si es un Cajón Arrebatado y calcular costo de llenado por cada opción
    local crateOptions = nil
    if s.tooltipShowCrateAnalysis then
        crateOptions = ExtractCrateOptionsFromTooltip(tooltip, tooltipData)
    end

    -- Filtrar crafteos donde este objeto es reactivo según profesiones seleccionadas
    local matchingReagentCrafts = {}
    if s.tooltipShowCraftsAsReagent and reagentRecipes then
        for i = 1, #reagentRecipes do
            local rec = reagentRecipes[i]
            if s.professions[rec.prof] then
                if (not s.tooltipOnlyProfitableCrafts) or (rec.ok and (rec.profit or 0) > 0) then
                    table.insert(matchingReagentCrafts, rec)
                end
            end
        end
    end

    -- Filtrar crafteo cuando este objeto es el producto terminado
    local bestOutputRecipe = nil
    if s.tooltipShowCraftAsOutput and outputRecipes and #outputRecipes > 0 then
        for i = 1, #outputRecipes do
            local rec = outputRecipes[i]
            if s.professions[rec.prof] then
                bestOutputRecipe = rec
                break
            end
        end
        if not bestOutputRecipe then
            bestOutputRecipe = outputRecipes[1]
        end
    end

    local hasCrossFactionData = webData and ((webData.aP10 or 0) > 0 or (webData.hP10 or 0) > 0 or (webData.gP10 or 0) > 0)
    local hasPriceSection = (s.tooltipShowPrice or s.tooltipShowSalesFlow or s.tooltipShowSchedule or s.tooltipShowCrossFaction) and (webData or localScan)
    local hasCraftOutputSection = bestOutputRecipe ~= nil
    local hasCraftReagentSection = #matchingReagentCrafts > 0
    local hasCrateSection = crateOptions ~= nil and #crateOptions > 0

    if not hasPriceSection and not hasCraftOutputSection and not hasCraftReagentSection and not hasCrateSection then
        return
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cff00ccff[Forever Market Audit]|r |cff94a3b8(/fma para abrir panel)|r")

    -- 1. PRECIOS EN SUBASTA (Prioriza Escaneo EN VIVO si el usuario vio el objeto en AH)
    if s.tooltipShowPrice then
        local hasLive = localScan and localScan.p10Price and localScan.p10Price > 0
        if hasLive then
            local refText = ""
            if webData and webData.p10 and webData.p10 > 0 and webData.p10 ~= localScan.p10Price then
                refText = string.format(" |cff94a3b8(API: %s)|r", self:FormatMoney(webData.p10))
            end
            tooltip:AddDoubleLine(
                "  |cff22c55ePrecio AH [EN VIVO]:|r",
                string.format("%s%s", self:FormatMoney(localScan.p10Price), refText),
                0.82, 0.86, 0.92, 1, 1, 1
            )
            tooltip:AddDoubleLine(
                "  Stock / Lotes (Vivo):",
                string.format("|cffffffff%d uds|r |cff94a3b8(%d lotes)|r", localScan.totalQuantity or 0, localScan.numListings or 1),
                0.82, 0.86, 0.92, 1, 1, 1
            )
        elseif webData then
            tooltip:AddDoubleLine(
                "  Precio AH (P10 Real):",
                self:FormatMoney(webData.p10),
                0.82, 0.86, 0.92, 1, 1, 1
            )
            tooltip:AddDoubleLine(
                "  Mediana / Stock:",
                string.format("%s |cff94a3b8(%d uds · %d lotes)|r", self:FormatMoney(webData.median), webData.qty or 0, webData.listings or 0),
                0.82, 0.86, 0.92, 1, 1, 1
            )
            if webData.bait then
                tooltip:AddLine(
                    string.format("  |cffff4444¡ALERTA BAIT! Mínimo engañoso en %s (Usa P10)|r", self:FormatMoney(webData.min))
                )
            end
        end
    end

    -- 1B. COMPARADOR DE LAS 3 SUBASTAS (ALIANZA #110 vs HORDA #113 vs GOBLINS #116)
    if s.tooltipShowCrossFaction and hasCrossFactionData then
        local aP10 = webData.aP10 or 0
        local hP10 = webData.hP10 or 0
        local gP10 = webData.gP10 or 0
        local aQty = webData.aQty or 0
        local hQty = webData.hQty or 0
        local gQty = webData.gQty or 0

        local playerFaction = UnitFactionGroup and UnitFactionGroup("player") or "Alliance"
        local hasLive = localScan and localScan.p10Price and localScan.p10Price > 0
        local myPrice = hasLive and localScan.p10Price or (playerFaction == "Horde" and hP10 or aP10)
        if myPrice <= 0 then
            myPrice = webData.p10 or 0
        end

        tooltip:AddLine("|cffffd100  Comparador 3 Subastas (Alianza / Horda / Goblins):|r")
        tooltip:AddDoubleLine(
            "    |cff38bdf8Alianza (#110):|r",
            aP10 > 0 and string.format("%s |cff94a3b8(%d uds)|r", self:FormatMoney(aP10), aQty) or "|cff64748bSin ofertas|r",
            0.85, 0.9, 1, 1, 1, 1
        )
        tooltip:AddDoubleLine(
            "    |cffff6b6bHorda (#113):|r",
            hP10 > 0 and string.format("%s |cff94a3b8(%d uds)|r", self:FormatMoney(hP10), hQty) or "|cff64748bSin ofertas|r",
            1, 0.85, 0.85, 1, 1, 1
        )

        if gP10 > 0 then
            local goblinNet = math.floor(gP10 * 0.85) -- Comisión neutral Goblin = 15%
            tooltip:AddDoubleLine(
                "    |cfff59e0bGoblins (#116):|r",
                string.format("%s |cff94a3b8(%d uds · Neto -15%%: %s)|r", self:FormatMoney(gP10), gQty, self:FormatMoney(goblinNet)),
                1, 0.9, 0.7, 1, 1, 1
            )
            if myPrice > 0 then
                local goblinProfit = goblinNet - myPrice
                local goblinRoi = (goblinProfit / myPrice) * 100
                if goblinProfit > 0 then
                    tooltip:AddDoubleLine(
                        "    |cff22c55eArbitraje Goblins:|r",
                        string.format("%s (|cff22c55e+%.1f%%|r) |cff22c55e¡CONVIENE GOBLINS!|r", self:FormatMoney(goblinProfit, true), goblinRoi),
                        0.85, 1, 0.85, 1, 1, 1
                    )
                else
                    tooltip:AddDoubleLine(
                        "    |cff94a3b8Arbitraje Goblins:|r",
                        string.format("%s |cff94a3b8(Mejor vender en tu facción)|r", self:FormatMoney(goblinProfit, true)),
                        0.8, 0.8, 0.8, 1, 1, 1
                    )
                end
            end
        else
            tooltip:AddDoubleLine(
                "    |cfff59e0bGoblins (#116):|r",
                "|cff64748bSin ofertas (Mercado vacío — ¡puedes fijar precio!)|r",
                1, 0.9, 0.7, 1, 1, 1
            )
        end
    end

    -- 2. FLUJO DE VENTAS (UDS/HORA Y UDS/DÍA)
    if s.tooltipShowSalesFlow and webData and (webData.soldD or 0) > 0 then
        tooltip:AddDoubleLine(
            "  Flujo de Ventas:",
            string.format(
                "%s |cffffffff~%.1f uds/h|r |cff94a3b8(~%s/día)|r",
                self:GetVelocityShort(webData.vel),
                webData.soldH or 0,
                tostring(webData.soldD or 0)
            ),
            0.82, 0.86, 0.92, 1, 1, 1
        )
    end

    -- 3. HORARIO VALLE / PICO Y ARBITRAJE
    if s.tooltipShowSchedule and webData then
        tooltip:AddDoubleLine(
            string.format("  |cff22c55eCompra Valle (%02dh UTC):|r", webData.valleyH or 6),
            self:FormatMoney(webData.valleyP10),
            0.82, 0.86, 0.92, 1, 1, 1
        )
        tooltip:AddDoubleLine(
            string.format("  |cfff59e0bVenta Pico (%02dh UTC):|r", webData.peakH or 21),
            self:FormatMoney(webData.peakP10),
            0.82, 0.86, 0.92, 1, 1, 1
        )
        local roiColor = (webData.roi and webData.roi > 0) and "|cff22c55e+" or "|cffff4444"
        tooltip:AddDoubleLine(
            "  Arbitraje Neto (-5% AH):",
            string.format("%s (%s%.1f%% ROI|r)", self:FormatMoney(webData.netProfit, true), roiColor, webData.roi or 0),
            0.82, 0.86, 0.92, 1, 1, 1
        )
    end

    -- 4. SI EL OBJETO ES UN PRODUCTO CRAFTEABLE (Costo vs Venta Neta)
    if hasCraftOutputSection and bestOutputRecipe then
        local r = bestOutputRecipe
        tooltip:AddLine(string.format("|cffffd100  Crafteo (%s · %dx):|r", r.prof, r.outQty or 1))
        if r.ok then
            tooltip:AddDoubleLine(
                "    Costo Mats -> Venta Neta:",
                string.format("%s -> %s", self:FormatMoney(r.cost), self:FormatMoney(r.sale)),
                0.78, 0.82, 0.88, 1, 1, 1
            )
            local verdict = (r.profit or 0) > 0 and "|cff22c55eCONVIENE CRAFTEAR|r" or "|cffff5555Mejor comprar|r"
            local roiCol = (r.roi or 0) > 0 and "|cff22c55e+" or "|cffff5555"
            tooltip:AddDoubleLine(
                "    Ganancia Crafteo:",
                string.format("%s (%s%.1f%%|r) %s", self:FormatMoney(r.profit, true), roiCol, r.roi or 0, verdict),
                0.78, 0.82, 0.88, 1, 1, 1
            )
        else
            tooltip:AddDoubleLine(
                "    Costo Mats Estimado:",
                string.format("%s |cff94a3b8(Sin precio completo en AH)|r", self:FormatMoney(r.cost)),
                0.78, 0.82, 0.88, 1, 1, 1
            )
        end
    end

    -- 5. POSIBLES CRAFTEOS QUE USAN ESTE OBJETO COMO MATERIAL (Según Profesiones Seleccionadas)
    if hasCraftReagentSection then
        if s.tooltipShiftForCrafts and not IsShiftKeyDown() then
            tooltip:AddLine(
                string.format("|cffffd100  [Mantén SHIFT para ver %d crafteos con este material]|r", #matchingReagentCrafts)
            )
        else
            local maxShow = tonumber(s.tooltipMaxCrafts) or 5
            tooltip:AddLine(
                string.format("|cffffd100  Posibles Crafteos (%d en tus profesiones):|r", #matchingReagentCrafts)
            )
            local limit = math.min(#matchingReagentCrafts, maxShow)
            for i = 1, limit do
                local rec = matchingReagentCrafts[i]
                local pTag = GetShortProfTag(rec.prof)
                local leftText = string.format("    |cffffffff%s|r |cff94a3b8[%s]|r", rec.name, pTag)
                local rightText
                if rec.ok then
                    local roiCol = (rec.roi or 0) > 0 and "|cff22c55e+" or "|cffff5555"
                    rightText = string.format(
                        "%s (%s%.0f%%|r) %s",
                        self:FormatMoney(rec.profit, true),
                        roiCol,
                        rec.roi or 0,
                        self:GetVelocityShort(rec.vel)
                    )
                else
                    rightText = "|cff888888Sin stock AH|r"
                end
                tooltip:AddDoubleLine(leftText, rightText, 0.9, 0.9, 0.9, 1, 1, 1)
            end
            if #matchingReagentCrafts > limit then
                tooltip:AddLine(
                    string.format("    |cff94a3b8... y %d crafteos más (abre /fma para ver todos)|r", #matchingReagentCrafts - limit)
                )
            end
        end
    end

    -- 6. ANÁLISIS DE CAJONES ARREBATADOS (Costo exacto de llenado por cada producto)
    if hasCrateSection and crateOptions then
        tooltip:AddLine("|cffffd100  Análisis de Cajón — Costo de Llenado (P10 AH):|r")
        local bestOpt = nil
        local worstOpt = nil

        for i = 1, #crateOptions do
            local opt = crateOptions[i]
            if opt.hasPrice then
                if not bestOpt then bestOpt = opt end
                worstOpt = opt
            end

            local isBest = (bestOpt == opt and opt.hasPrice)
            local prefix = isBest and "    |cff22c55e[MEJOR]|r " or "    |cff94a3b8•|r "
            local leftText = string.format("%s|cffffffff%dx %s|r", prefix, opt.qty, opt.displayName)
            local rightText
            if opt.hasPrice then
                rightText = string.format(
                    "%s |cff94a3b8(%s/u)|r",
                    self:FormatMoney(opt.totalCost),
                    self:FormatMoney(opt.unitP10)
                )
            else
                rightText = "|cff888888Sin precio AH|r"
            end
            tooltip:AddDoubleLine(leftText, rightText, 0.9, 0.9, 0.9, 1, 1, 1)
        end

        if bestOpt and bestOpt.hasPrice then
            local cratePrice = (localScan and localScan.p10Price and localScan.p10Price > 0)
                and localScan.p10Price
                or (webData and webData.p10 or 0)

            if cratePrice > 0 then
                local totalWithCrate = cratePrice + bestOpt.totalCost
                tooltip:AddDoubleLine(
                    "    |cff38bdf8Total (Cajón + Mejor Opción):|r",
                    self:FormatMoney(totalWithCrate),
                    0.85, 0.9, 1, 1, 1, 1
                )
            end

            if worstOpt and worstOpt ~= bestOpt and worstOpt.totalCost > bestOpt.totalCost then
                local savings = worstOpt.totalCost - bestOpt.totalCost
                tooltip:AddDoubleLine(
                    "    |cff22c55eAhorro vs. opción más cara:|r",
                    self:FormatMoney(savings, true),
                    0.85, 0.95, 0.85, 1, 1, 1
                )
            end
        end
    end

    tooltip:Show()
end

function FMA:RegisterTooltipHooks()
    if self._tooltipHooked then
        return
    end
    self._tooltipHooked = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if data and data.id then
                FMA:AppendMarketTooltip(tooltip, data.id, data)
            end
        end)
    else
        local function hookClassicTooltip(tt)
            if tt and tt.HookScript then
                tt:HookScript("OnTooltipSetItem", function(selfTooltip)
                    local _, itemLink = selfTooltip:GetItem()
                    if itemLink then
                        local itemID = tonumber(string.match(itemLink, "item:(%d+)"))
                        if itemID then
                            FMA:AppendMarketTooltip(selfTooltip, itemID)
                        end
                    end
                end)
            end
        end
        hookClassicTooltip(GameTooltip)
        hookClassicTooltip(ItemRefTooltip)
    end
end
