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

function FMA:AppendMarketTooltip(tooltip, itemID)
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

    local hasPriceSection = (s.tooltipShowPrice or s.tooltipShowSalesFlow or s.tooltipShowSchedule) and (webData or localScan)
    local hasCraftOutputSection = bestOutputRecipe ~= nil
    local hasCraftReagentSection = #matchingReagentCrafts > 0

    if not hasPriceSection and not hasCraftOutputSection and not hasCraftReagentSection then
        return
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cff00ccff[Forever Market Audit]|r |cff94a3b8(/fma para abrir panel)|r")

    -- 1. PRECIOS EN SUBASTA (P10 ANTI-BAIT, MEDIANA, LIQUIDEZ)
    if s.tooltipShowPrice and webData then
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

    if s.tooltipShowPrice and localScan then
        tooltip:AddDoubleLine(
            "  |cff38bdf8Escaneo Local AH (P10):|r",
            string.format("%s |cff94a3b8(%d uds)|r", self:FormatMoney(localScan.p10Price), localScan.totalQuantity or 0),
            0.82, 0.86, 0.92, 1, 1, 1
        )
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
                FMA:AppendMarketTooltip(tooltip, data.id)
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
