-- =============================================================================
-- ForeverMarketAudit.lua — Punto de Entrada, Eventos AH y Comandos Slash (/fma)
-- WoW: Forever (1.60.1_70399) | Interface: 106001 | 100% ToS-Compliant
-- =============================================================================

local ADDON_NAME, FMA = ...
local eventFrame = CreateFrame("Frame", "ForeverMarketAuditEventFrame")

local function UpdatePlayerMetadata()
    ForeverMarketAuditDB.meta = ForeverMarketAuditDB.meta or {}
    ForeverMarketAuditDB.meta.player = UnitName("player") or "Odin"
    ForeverMarketAuditDB.meta.faction = UnitFactionGroup("player") or "Alliance"
    ForeverMarketAuditDB.meta.houseId = ForeverMarketAuditDB.meta.houseId or 110
    ForeverMarketAuditDB.meta.region = "us"
    ForeverMarketAuditDB.meta.version = FMA.VERSION
end

-- 1. Captura de Materias Primas (Commodities) al usar la Casa de Subastas
local function OnCommoditySearchResultsUpdated(itemID)
    if not itemID or not C_AuctionHouse or not C_AuctionHouse.GetNumCommoditySearchResults then
        return
    end

    local numResults = C_AuctionHouse.GetNumCommoditySearchResults(itemID)
    if not numResults or numResults <= 0 then
        return
    end

    local offers = {}
    for i = 1, numResults do
        local res = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
        if res and res.unitPrice and res.unitPrice > 0 and res.quantity and res.quantity > 0 then
            table.insert(offers, {
                unitPrice = res.unitPrice,
                quantity = res.quantity,
            })
        end
    end

    local stats = FMA:ComputeWeightedStats(offers)
    if stats then
        local now = GetServerTime and GetServerTime() or time()
        ForeverMarketAuditDB.meta.lastScanTime = now
        ForeverMarketAuditDB.latestItems = ForeverMarketAuditDB.latestItems or {}
        ForeverMarketAuditDB.latestItems[itemID] = {
            minPrice = stats.minPrice,
            p10Price = stats.p10Price,
            medianPrice = stats.medianPrice,
            totalQuantity = stats.totalQuantity,
            numListings = stats.numListings,
            timestamp = now,
            offers = offers,
        }
    end
end

-- 2. Captura de Equipo y Objetos No Apilables (buyoutAmount)
local function OnItemSearchResultsUpdated(itemKey)
    if not itemKey or not itemKey.itemID or not C_AuctionHouse or not C_AuctionHouse.GetNumItemSearchResults then
        return
    end

    local itemID = itemKey.itemID
    local numResults = C_AuctionHouse.GetNumItemSearchResults(itemKey)
    if not numResults or numResults <= 0 then
        return
    end

    local offers = {}
    for i = 1, numResults do
        local res = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if res and res.buyoutAmount and res.buyoutAmount > 0 then
            local qty = math.max(1, res.quantity or 1)
            table.insert(offers, {
                unitPrice = math.floor(res.buyoutAmount / qty),
                quantity = qty,
            })
        end
    end

    local stats = FMA:ComputeWeightedStats(offers)
    if stats then
        local now = GetServerTime and GetServerTime() or time()
        ForeverMarketAuditDB.meta.lastScanTime = now
        ForeverMarketAuditDB.latestItems = ForeverMarketAuditDB.latestItems or {}
        ForeverMarketAuditDB.latestItems[itemID] = {
            minPrice = stats.minPrice,
            p10Price = stats.p10Price,
            medianPrice = stats.medianPrice,
            totalQuantity = stats.totalQuantity,
            numListings = stats.numListings,
            timestamp = now,
            offers = offers,
        }
    end
end

-- 3. Captura en VIVO de resultados generales de búsqueda en la Casa de Subastas (ej. al buscar "cajon", "barra", etc.)
local function CaptureBrowseResults(results)
    if not results or #results == 0 then
        return
    end

    local now = GetServerTime and GetServerTime() or time()
    ForeverMarketAuditDB.meta.lastScanTime = now
    ForeverMarketAuditDB.latestItems = ForeverMarketAuditDB.latestItems or {}

    for i = 1, #results do
        local r = results[i]
        if r and r.itemKey and r.itemKey.itemID and r.minPrice and r.minPrice > 0 then
            local itemID = r.itemKey.itemID
            local qty = r.totalQuantity or 1
            ForeverMarketAuditDB.latestItems[itemID] = {
                minPrice = r.minPrice,
                p10Price = r.minPrice,
                medianPrice = r.minPrice,
                totalQuantity = qty,
                numListings = math.max(1, r.numListings or 1),
                timestamp = now,
                liveBrowse = true,
            }
        end
    end
end

-- Eventos principales
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")
eventFrame:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
eventFrame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
eventFrame:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        FMA:InitDB()
        FMA:BuildIndexes()
        FMA:RegisterTooltipHooks()
    elseif event == "PLAYER_LOGIN" then
        UpdatePlayerMetadata()
        FMA:RegisterBlizzardOptions()
        FMA:CreateMinimapButton()

        local itemCount = ForeverMarketData and ForeverMarketData.totalItems or 0
        local recCount = ForeverMarketData and ForeverMarketData.totalRecipes or 0
        print(string.format(
            "|cff00ccff[ForeverMarketAudit v%s]|r Cargado (%d ítems · %d recetas · %d profesiones activas). Usa |cffffd100/fma|r para abrir el panel o |cffffd100/fma options|r para configurar.",
            FMA.VERSION,
            itemCount,
            recCount,
            FMA:CountSelectedProfessions()
        ))
    elseif event == "AUCTION_HOUSE_SHOW" then
        UpdatePlayerMetadata()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        OnCommoditySearchResultsUpdated(arg1)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        OnItemSearchResultsUpdated(arg1)
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        if C_AuctionHouse and C_AuctionHouse.GetBrowseResults then
            CaptureBrowseResults(C_AuctionHouse.GetBrowseResults())
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if type(arg1) == "table" then
            CaptureBrowseResults(arg1)
        end
    end
end)

-- Comandos Slash
SLASH_FOREVERMARKETAUDIT1 = "/fma"
SLASH_FOREVERMARKETAUDIT2 = "/forevermarket"
SlashCmdList["FOREVERMARKETAUDIT"] = function(msg)
    local cmd = string.lower(string.trim and string.trim(msg or "") or (msg or ""))

    if cmd == "options" or cmd == "opciones" or cmd == "config" then
        FMA:ToggleMainWindow(3)
    elseif cmd == "lab" or cmd == "profesiones" or cmd == "prof" then
        FMA:ToggleMainWindow(2)
    elseif cmd == "radar" then
        FMA:ToggleMainWindow(1)
    elseif cmd == "status" then
        local localCount = 0
        if ForeverMarketAuditDB and ForeverMarketAuditDB.latestItems then
            for _ in pairs(ForeverMarketAuditDB.latestItems) do
                localCount = localCount + 1
            end
        end
        local webItems = ForeverMarketData and ForeverMarketData.totalItems or 0
        local webRecipes = ForeverMarketData and ForeverMarketData.totalRecipes or 0
        print(string.format(
            "|cff00ccff[ForeverMarketAudit v%s]|r Web: %d ítems y %d recetas | Escaneo Local: %d ítems | Profesiones marcadas: %d/12.",
            FMA.VERSION, webItems, webRecipes, localCount, FMA:CountSelectedProfessions()
        ))
    elseif cmd == "reset" then
        ForeverMarketAuditDB.latestItems = {}
        print("|cff00ccff[ForeverMarketAudit]|r Caché de escaneo local limpiada.")
    else
        FMA:ToggleMainWindow()
    end
end
