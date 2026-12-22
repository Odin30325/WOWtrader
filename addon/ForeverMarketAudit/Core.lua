-- =============================================================================
-- Core.lua — Utilidades, SavedVariables, Índices de Recetas y Detección de Profesiones
-- Forever Market Audit v2.0 (WoW: Forever 1.60.1_70399 | Interface 106001)
-- =============================================================================

local ADDON_NAME, FMA = ...
_G.ForeverMarketAuditNS = FMA

FMA.VERSION = "2.1.0"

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
    tooltipShowCrateAnalysis = true,
    tooltipShowCrossFaction = true,
    tooltipOnlyProfitableCrafts = true,
    tooltipShiftForCrafts = false,
    tooltipMaxCrafts = 5,
    minimapAngle = 215,
    minimapHidden = false,
}

FMA.recipesByOutput = {}
FMA.recipesByReagent = {}
FMA.sortedItemsList = {}
FMA.itemsByNormName = {}
FMA.normItemsArray = {}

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

-- Normaliza texto UTF-8 (español/inglés) a minúsculas sin tildes para empatar nombres de cajones
function FMA:NormalizeText(str)
    if not str then return "" end
    local s = string.lower(str)
    s = s:gsub("Á", "a"):gsub("á", "a")
    s = s:gsub("É", "e"):gsub("é", "e")
    s = s:gsub("Í", "i"):gsub("í", "i")
    s = s:gsub("Ó", "o"):gsub("ó", "o")
    s = s:gsub("Ú", "u"):gsub("ú", "u")
    s = s:gsub("Ü", "u"):gsub("ü", "u")
    s = s:gsub("Ñ", "n"):gsub("ñ", "n")
    s = s:gsub("[%.,:;!%?%(%)%[%]]", "")
    s = s:gsub("%s+", " ")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local function SingularizeWord(word)
    if #word <= 3 then
        return { word }
    end
    local forms = { word }
    -- Plural en -ces -> -z (ej. peces -> pez, raices -> raiz)
    if word:sub(-3) == "ces" then
        table.insert(forms, word:sub(1, -4) .. "z")
    end
    -- Plural en -es -> "" (ej. flores -> flor, pociones -> pocion, cinturones -> cinturon)
    if word:sub(-2) == "es" and #word > 4 then
        table.insert(forms, word:sub(1, -3))
    end
    -- Plural en -s -> "" (ej. hojasuenos -> hojasueno, salviargentas -> salviargenta, setelos -> setelo)
    if word:sub(-1) == "s" and #word > 3 then
        table.insert(forms, word:sub(1, -2))
    end
    return forms
end

-- Resuelve nombres en plural (ej. "hojasueños", "salviargentas de montaña", "flores de plaga")
-- contra el catálogo indexado ForeverMarketData.items
function FMA:FindItemByPluralName(rawName)
    local norm = self:NormalizeText(rawName)
    if norm == "" then return nil end

    -- 1. Coincidencia exacta
    if self.itemsByNormName[norm] then
        return self.itemsByNormName[norm]
    end

    -- Separar palabras
    local words = {}
    for w in norm:gmatch("%S+") do
        table.insert(words, w)
    end
    if #words == 0 then return nil end

    -- 2. Probar singularizando la primera palabra (cubre "hojasueños", "salviargentas de montaña", "flores de plaga", "setelos")
    local firstForms = SingularizeWord(words[1])
    for _, f1 in ipairs(firstForms) do
        local candidate = f1
        for i = 2, #words do
            candidate = candidate .. " " .. words[i]
        end
        if self.itemsByNormName[candidate] then
            return self.itemsByNormName[candidate]
        end
    end

    -- 3. Probar singularizando las 2 primeras palabras (cubre "cueros ligeros", "paños runicos", "barras pesadas")
    if #words >= 2 then
        local secondForms = SingularizeWord(words[2])
        for _, f1 in ipairs(firstForms) do
            for _, f2 in ipairs(secondForms) do
                local candidate = f1 .. " " .. f2
                for i = 3, #words do
                    candidate = candidate .. " " .. words[i]
                end
                if self.itemsByNormName[candidate] then
                    return self.itemsByNormName[candidate]
                end
            end
        end
    end

    -- 4. Probar singularizando todas las palabras (cubre "pociones de mana menores", etc.)
    local allSing = {}
    for i = 1, #words do
        local forms = SingularizeWord(words[i])
        allSing[i] = forms[#forms]
    end
    local fullCand = table.concat(allSing, " ")
    if self.itemsByNormName[fullCand] then
        return self.itemsByNormName[fullCand]
    end

    -- 5. Búsqueda de respaldo por prefijo/raíz más corta
    local bestMatch = nil
    local bestLen = 999
    for i = 1, #self.normItemsArray do
        local entry = self.normItemsArray[i]
        local eName = entry.norm
        if eName == fullCand or eName:sub(1, #fullCand) == fullCand or fullCand:sub(1, #eName) == eName then
            if math.abs(#eName - #fullCand) <= 3 and #eName < bestLen then
                bestMatch = entry
                bestLen = #eName
            end
        end
    end

    return bestMatch
end

-- Construir índices rápidos O(1) en memoria al iniciar el juego
function FMA:BuildIndexes()
    wipe(self.recipesByOutput)
    wipe(self.recipesByReagent)
    wipe(self.sortedItemsList)
    wipe(self.itemsByNormName)
    wipe(self.normItemsArray)

    if not ForeverMarketData then
        return
    end

    -- 1. Lista de ítems para el Radar in-game e índice por nombre normalizado (para Cajones)
    if ForeverMarketData.items then
        for itemID, info in pairs(ForeverMarketData.items) do
            local entry = {
                itemID = itemID,
                data = info,
            }
            table.insert(self.sortedItemsList, entry)

            if info.name then
                local norm = self:NormalizeText(info.name)
                if norm ~= "" then
                    local existing = self.itemsByNormName[norm]
                    if not existing or (info.qty or 0) > (existing.data.qty or 0) then
                        self.itemsByNormName[norm] = entry
                    end
                    table.insert(self.normItemsArray, {
                        itemID = itemID,
                        data = info,
                        norm = norm,
                    })
                end
            end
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
