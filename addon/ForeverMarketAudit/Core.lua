-- =============================================================================
-- Core.lua — Utilidades, SavedVariables, Índices de Recetas y Detección de Profesiones
-- Forever Market Audit v2.0 (WoW: Forever 1.60.1_70399 | Interface 106001)
-- =============================================================================

local ADDON_NAME, FMA = ...
_G.ForeverMarketAuditNS = FMA

FMA.VERSION = "2.0.0"

FMA.PROFESSIONS = {
    "Ingeniería",
    "Minería",
    "Alquimia",
    "Herrería",
    "Cocina",
    "Sastrería",
    "Peletería",
    "Encantamiento",
    "Primeros auxilios",
    "Pesca",
    "Herboristería",
    "Desuello",
}

-- Mapeo de nombres de profesión (inglés/español/variantes) al nombre canónico del catálogo
local PROF_NAME_MAP = {
    ["engineering"] = "Ingeniería",
    ["ingeniería"] = "Ingeniería",
    ["ingenieria"] = "Ingeniería",
    ["mining"] = "Minería",
    ["minería"] = "Minería",
    ["mineria"] = "Minería",
    ["alchemy"] = "Alquimia",
    ["alquimia"] = "Alquimia",
    ["blacksmithing"] = "Herrería",
    ["herrería"] = "Herrería",
    ["herreria"] = "Herrería",
    ["cooking"] = "Cocina",
    ["cocina"] = "Cocina",
    ["tailoring"] = "Sastrería",
    ["sastrería"] = "Sastrería",
    ["sastreria"] = "Sastrería",
    ["leatherworking"] = "Peletería",
    ["peletería"] = "Peletería",
    ["peleteria"] = "Peletería",
    ["enchanting"] = "Encantamiento",
    ["encantamiento"] = "Encantamiento",
    ["first aid"] = "Primeros auxilios",
    ["primeros auxilios"] = "Primeros auxilios",
    ["fishing"] = "Pesca",
    ["pesca"] = "Pesca",
    ["herbalism"] = "Herboristería",
    ["herboristería"] = "Herboristería",
    ["herboristeria"] = "Herboristería",
    ["skinning"] = "Desuello",
    ["desuello"] = "Desuello",
}

FMA.DEFAULT_SETTINGS = {
    professions = {
        ["Ingeniería"] = true,
        ["Minería"] = true,
        ["Alquimia"] = true,
        ["Herrería"] = true,
        ["Cocina"] = true,
        ["Sastrería"] = true,
        ["Peletería"] = false,
        ["Encantamiento"] = false,
        ["Primeros auxilios"] = false,
        ["Pesca"] = false,
        ["Herboristería"] = false,
        ["Desuello"] = false,
    },
    tooltipShowPrice = true,
    tooltipShowSchedule = true,
    tooltipShowSalesFlow = true,
    tooltipShowCraftsAsReagent = true,
    tooltipShowCraftAsOutput = true,
    tooltipOnlyProfitableCrafts = true,
    tooltipShiftForCrafts = false,
    tooltipMaxCrafts = 5,
    minimapAngle = 215,
    minimapHidden = false,
}

FMA.recipesByOutput = {}
FMA.recipesByReagent = {}
FMA.sortedItemsList = {}

-- Inicializar SavedVariables de forma segura preservando configuraciones previas
function FMA:InitDB()
    ForeverMarketAuditDB = ForeverMarketAuditDB or {}
    ForeverMarketAuditDB.meta = ForeverMarketAuditDB.meta or {
        player = "Desconocido",
        faction = "Alliance",
        houseId = 110,
        region = "us",
        version = FMA.VERSION,
        lastScanTime = 0,
    }
    ForeverMarketAuditDB.latestItems = ForeverMarketAuditDB.latestItems or {}
    ForeverMarketAuditDB.settings = ForeverMarketAuditDB.settings or {}

    local s = ForeverMarketAuditDB.settings
    for k, v in pairs(FMA.DEFAULT_SETTINGS) do
        if k == "professions" then
            s.professions = s.professions or {}
            for pk, pv in pairs(v) do
                if s.professions[pk] == nil then
                    s.professions[pk] = pv
                end
            end
        elseif s[k] == nil then
            s[k] = v
        end
    end

    self.settings = s
end

-- Formateador de cobre a texto coloreado estilo WoW
function FMA:FormatMoney(copperAmount, showSign)
    if not copperAmount then
        return "|cff888888Sin datos|r"
    end
    local num = math.floor(copperAmount + 0.5)
    if num == 0 then
        return "|cff8888880c|r"
    end

    local negative = num < 0
    local absVal = math.abs(num)
    local gold = math.floor(absVal / 10000)
    local silver = math.floor((absVal % 10000) / 100)
    local copper = absVal % 100

    local str = ""
    if gold > 0 then
        str = str .. string.format("|cffffd100%dg|r", gold)
    end
    if silver > 0 or gold > 0 then
        if str ~= "" then str = str .. " " end
        str = str .. string.format("|cffe6e6e6%02ds|r", silver)
    end
    if str ~= "" then str = str .. " " end
    str = str .. string.format("|cffeda55f%02dc|r", copper)

    if negative then
        return "|cffff4444-" .. str .. "|r"
    elseif showSign then
        return "|cff22c55e+" .. str .. "|r"
    end
    return str
end

function FMA:GetVelocityText(vel)
    if vel == "fast" then
        return "|cff22c55eRápida|r"
    elseif vel == "medium" then
        return "|cff38bdf8Media|r"
    end
    return "|cff94a3b8Lenta|r"
end

function FMA:GetVelocityShort(vel)
    if vel == "fast" then
        return "|cff22c55e[Rápida]|r"
    elseif vel == "medium" then
        return "|cff38bdf8[Media]|r"
    end
    return "|cff94a3b8[Lenta]|r"
end

-- Algoritmo Anti-Manipulación en Lua (Cálculo de P10 y Mediana ponderada por cantidad)
function FMA:ComputeWeightedStats(offers)
    if not offers or #offers == 0 then
        return nil
    end

    table.sort(offers, function(a, b)
        return a.unitPrice < b.unitPrice
    end)

    local totalQty = 0
    for i = 1, #offers do
        totalQty = totalQty + (offers[i].quantity or 1)
    end

    if totalQty <= 0 then
        return nil
    end

    local minPrice = offers[1].unitPrice
    local targetP10 = math.max(1, math.floor(0.10 * totalQty))
    local targetMedian = math.max(1, math.floor(0.50 * totalQty))

    local acc = 0
    local p10Price = minPrice
    local p10Found = false
    local medianPrice = minPrice

    for i = 1, #offers do
        acc = acc + (offers[i].quantity or 1)
        if not p10Found and acc >= targetP10 then
            p10Price = offers[i].unitPrice
            p10Found = true
        end
        if acc >= targetMedian then
            medianPrice = offers[i].unitPrice
            break
        end
    end

    return {
        minPrice = minPrice,
        p10Price = p10Price,
        medianPrice = medianPrice,
        totalQuantity = totalQty,
        numListings = #offers,
    }
end

-- Construir índices rápidos O(1) en memoria al iniciar el juego
function FMA:BuildIndexes()
    wipe(self.recipesByOutput)
    wipe(self.recipesByReagent)
    wipe(self.sortedItemsList)

    if not ForeverMarketData then
        return
    end

    -- 1. Lista de ítems para el Radar in-game
    if ForeverMarketData.items then
        for itemID, info in pairs(ForeverMarketData.items) do
            table.insert(self.sortedItemsList, {
                itemID = itemID,
                data = info,
            })
        end
        table.sort(self.sortedItemsList, function(a, b)
            local roiA = a.data.roi or 0
            local roiB = b.data.roi or 0
            if roiA ~= roiB then
                return roiA > roiB
            end
            return (a.data.qty or 0) > (b.data.qty or 0)
        end)
    end

    -- 2. Índices de recetas por producto final (outId) y por material (reagents)
    if ForeverMarketData.recipes then
        for i = 1, #ForeverMarketData.recipes do
            local rec = ForeverMarketData.recipes[i]
            if rec.outId then
                self.recipesByOutput[rec.outId] = self.recipesByOutput[rec.outId] or {}
                table.insert(self.recipesByOutput[rec.outId], rec)
            end
            if rec.reagents then
                for j = 1, #rec.reagents do
                    local rg = rec.reagents[j]
                    if rg.id then
                        self.recipesByReagent[rg.id] = self.recipesByReagent[rg.id] or {}
                        table.insert(self.recipesByReagent[rg.id], rec)
                    end
                end
            end
        end

        -- Ordenar recetas de cada índice por mejor oportunidad (score) y ganancia neta
        local function sortRecipes(a, b)
            if a.ok ~= b.ok then
                return a.ok and not b.ok
            end
            local sA = a.score or 0
            local sB = b.score or 0
            if sA ~= sB then
                return sA > sB
            end
            return (a.profit or 0) > (b.profit or 0)
        end

        for _, list in pairs(self.recipesByOutput) do
            table.sort(list, sortRecipes)
        end
        for _, list in pairs(self.recipesByReagent) do
            table.sort(list, sortRecipes)
        end
    end
end

-- Detecta automáticamente las profesiones aprendidas por el personaje actual
function FMA:DetectCharacterProfessions()
    if not GetProfessions or not GetProfessionInfo then
        return 0
    end

    local prof1, prof2, archaeology, fishing, cooking, firstAid = GetProfessions()
    local indices = { prof1, prof2, archaeology, fishing, cooking, firstAid }
    local detected = {}
    local count = 0

    for _, idx in ipairs(indices) do
        if idx then
            local name = GetProfessionInfo(idx)
            if name then
                local canonical = PROF_NAME_MAP[string.lower(name)]
                if canonical then
                    detected[canonical] = true
                    count = count + 1
                end
            end
        end
    end

    if count > 0 then
        for _, pName in ipairs(self.PROFESSIONS) do
            self.settings.professions[pName] = detected[pName] and true or false
        end
    end

    return count
end

function FMA:CountSelectedProfessions()
    local c = 0
    if not self.settings or not self.settings.professions then
        return 0
    end
    for _, pName in ipairs(self.PROFESSIONS) do
        if self.settings.professions[pName] then
            c = c + 1
        end
    end
    return c
end
