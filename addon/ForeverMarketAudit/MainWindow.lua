-- =============================================================================
-- MainWindow.lua — Ventana Principal In-Game (/fma) + Botón en Minimapa
-- Pestañas: 1. Radar de Mercado | 2. Laboratorio de Profesiones | 3. Opciones
-- Paginado de 10 en 10 para máximo rendimiento y 0 caída de FPS.
-- =============================================================================

local ADDON_NAME, FMA = ...

local PAGE_SIZE = 10

local RADAR_CATEGORIES = {
    "Todas",
    "Armas",
    "Armaduras",
    "Bolsas y Contenedores",
    "Alquimia y Pociones",
    "Cocina y Pesca",
    "Ingeniería",
    "Minería",
    "Herboristería",
    "Sastrería y Peletería",
    "Encantamiento",
    "Recetas y Patrones",
    "Materiales y Otros",
}

local LAB_SORT_MODES = {
    { key = "opportunity", label = "Orden: Mejor Oportunidad (ROI+Flujo)" },
    { key = "sales_flow", label = "Orden: Mayor Flujo (uds/h)" },
    { key = "roi", label = "Orden: Mayor ROI %" },
    { key = "hourly_profit", label = "Orden: Ganancia / Hora" },
    { key = "net_profit", label = "Orden: Ganancia Neta" },
}

local function ApplyDarkBackdrop(frame, bgAlpha)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true,
            tileSize = 16,
            edgeSize = 14,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        frame:SetBackdropColor(0.05, 0.08, 0.14, bgAlpha or 0.96)
        frame:SetBackdropBorderColor(0.22, 0.48, 0.72, 0.9)
    end
end

function FMA:CreateMainWindow()
    if self.mainFrame then
        return self.mainFrame
    end

    local f = CreateFrame("Frame", "ForeverMarketAuditMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(840, 565)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("HIGH")
    f:Hide()
    ApplyDarkBackdrop(f, 0.96)

    table.insert(UISpecialFrames, "ForeverMarketAuditMainFrame")

    -- Cabecera
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    title:SetText("|cff00ccffForever Market Audit|r |cffffd100v2.0|r")

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    local itemCount = ForeverMarketData and ForeverMarketData.totalItems or 0
    local recCount = ForeverMarketData and ForeverMarketData.totalRecipes or 0
    local hId = ForeverMarketData and ForeverMarketData.houseId or 110
    subtitle:SetText(string.format("|cff94a3b8House #%d · %d ítems · %d recetas oficiales · Algoritmo P10 Anti-Bait|r", hId, itemCount, recCount))

    -- Botón Cerrar
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)

    -- Contenedores de Pestañas
    local tabButtons = {}
    local tabFrames = {}
    local activeTabIndex = 1

    local function SelectTab(idx)
        activeTabIndex = idx
        for i, pane in ipairs(tabFrames) do
            if i == idx then
                pane:Show()
                tabButtons[i]:Disable()
            else
                pane:Hide()
                tabButtons[i]:Enable()
            end
        end
        if idx == 1 and f.RefreshRadar then
            f.RefreshRadar()
        elseif idx == 2 and f.RefreshLab then
            f.RefreshLab()
        elseif idx == 3 and tabFrames[3].RefreshOptions then
            tabFrames[3].RefreshOptions()
        end
    end

    local tabLabels = {
        "1. Radar de Mercado",
        "2. Laboratorio de Profesiones",
        "3. Opciones y Tooltips",
    }

    for i, label in ipairs(tabLabels) do
        local tb = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        tb:SetSize(200, 26)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", 16 + (i - 1) * 208, -52)
        tb:SetText(label)
        tb:SetScript("OnClick", function()
            SelectTab(i)
        end)
        tabButtons[i] = tb

        local pane = CreateFrame("Frame", nil, f, "BackdropTemplate")
        pane:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -84)
        pane:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
        ApplyDarkBackdrop(pane, 0.72)
        pane:Hide()
        tabFrames[i] = pane
    end

    -- =========================================================================
    -- PESTAÑA 1: RADAR DE MERCADO (10 por hoja)
    -- =========================================================================
    local radarPane = tabFrames[1]
    local radarState = {
        page = 1,
        catIndex = 1,
        search = "",
        onlyGoblinArb = false,
        filtered = {},
    }

    local radarSearchBox = CreateFrame("EditBox", nil, radarPane, "InputBoxTemplate")
    radarSearchBox:SetSize(205, 24)
    radarSearchBox:SetPoint("TOPLEFT", radarPane, "TOPLEFT", 16, -12)
    radarSearchBox:SetAutoFocus(false)
    radarSearchBox:SetMaxLetters(40)

    local radarSearchHint = radarPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    radarSearchHint:SetPoint("LEFT", radarSearchBox, "LEFT", 6, 0)
    radarSearchHint:SetText("Buscar objeto o ID...")

    local radarCatBtn = CreateFrame("Button", nil, radarPane, "UIPanelButtonTemplate")
    radarCatBtn:SetSize(195, 24)
    radarCatBtn:SetPoint("LEFT", radarSearchBox, "RIGHT", 8, 0)
    radarCatBtn:SetText("Categoría: Todas")

    local goblinCB = CreateFrame("CheckButton", nil, radarPane, "UICheckButtonTemplate")
    goblinCB:SetPoint("LEFT", radarCatBtn, "RIGHT", 8, 0)
    goblinCB:SetSize(22, 22)
    local goblinLbl = goblinCB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goblinLbl:SetPoint("LEFT", goblinCB, "RIGHT", 2, 0)
    goblinLbl:SetText("|cfff59e0bSolo Arbitraje Goblins (-15%)|r")

    local radarCountLbl = radarPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    radarCountLbl:SetPoint("TOPRIGHT", radarPane, "TOPRIGHT", -16, -17)
    radarCountLbl:SetText("")

    -- Encabezados de tabla Radar
    local radarHeaders = {
        { text = "Objeto (Pasa el cursor para Tooltip)", x = 14 },
        { text = "P10 Real", x = 280 },
        { text = "Valle / Pico", x = 395 },
        { text = "Flujo Venta", x = 515 },
        { text = "Ganancia", x = 625 },
        { text = "ROI %", x = 730 },
    }
    for _, h in ipairs(radarHeaders) do
        local fs = radarPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", radarPane, "TOPLEFT", h.x, -46)
        fs:SetText("|cff38bdf8" .. h.text .. "|r")
    end

    local radarRows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, radarPane, "BackdropTemplate")
        row:SetPoint("TOPLEFT", radarPane, "TOPLEFT", 10, -64 - (i - 1) * 34)
        row:SetSize(792, 32)
        if row.SetBackdrop then
            row:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background" })
            row:SetBackdropColor(0.09, 0.13, 0.21, (i % 2 == 0) and 0.65 or 0.42)
        end

        row.nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.nameFS:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.nameFS:SetWidth(258)
        row.nameFS:SetJustifyH("LEFT")

        row.p10FS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.p10FS:SetPoint("LEFT", row, "LEFT", 270, 0)
        row.p10FS:SetWidth(110)
        row.p10FS:SetJustifyH("LEFT")

        row.schedFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.schedFS:SetPoint("LEFT", row, "LEFT", 385, 0)
        row.schedFS:SetWidth(115)
        row.schedFS:SetJustifyH("LEFT")

        row.flowFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.flowFS:SetPoint("LEFT", row, "LEFT", 505, 0)
        row.flowFS:SetWidth(105)
        row.flowFS:SetJustifyH("LEFT")

        row.profitFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.profitFS:SetPoint("LEFT", row, "LEFT", 615, 0)
        row.profitFS:SetWidth(100)
        row.profitFS:SetJustifyH("LEFT")

        row.roiFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.roiFS:SetPoint("LEFT", row, "LEFT", 720, 0)
        row.roiFS:SetWidth(65)
        row.roiFS:SetJustifyH("RIGHT")

        row:SetScript("OnEnter", function(selfRow)
            if selfRow.SetBackdropColor then
                selfRow:SetBackdropColor(0.16, 0.26, 0.40, 0.9)
            end
            if selfRow.itemID then
                GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(selfRow.itemID)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(selfRow)
            if selfRow.SetBackdropColor then
                selfRow:SetBackdropColor(0.09, 0.13, 0.21, (i % 2 == 0) and 0.65 or 0.42)
            end
            GameTooltip:Hide()
        end)

        radarRows[i] = row
    end

    -- Paginación Radar
    local radarPrevBtn = CreateFrame("Button", nil, radarPane, "UIPanelButtonTemplate")
    radarPrevBtn:SetSize(95, 24)
    radarPrevBtn:SetPoint("BOTTOMLEFT", radarPane, "BOTTOMLEFT", 14, 12)
    radarPrevBtn:SetText("< Anterior")

    local radarPageFS = radarPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    radarPageFS:SetPoint("BOTTOM", radarPane, "BOTTOM", 0, 18)

    local radarNextBtn = CreateFrame("Button", nil, radarPane, "UIPanelButtonTemplate")
    radarNextBtn:SetSize(95, 24)
    radarNextBtn:SetPoint("BOTTOMRIGHT", radarPane, "BOTTOMRIGHT", -14, 12)
    radarNextBtn:SetText("Siguiente >")

    local function RenderRadarPage()
        local total = #radarState.filtered
        local totalPages = math.max(1, math.ceil(total / PAGE_SIZE))
        if radarState.page > totalPages then radarState.page = totalPages end
        if radarState.page < 1 then radarState.page = 1 end

        local startIdx = (radarState.page - 1) * PAGE_SIZE
        for i = 1, PAGE_SIZE do
            local row = radarRows[i]
            local entry = radarState.filtered[startIdx + i]
            if entry then
                local d = entry.data
                row.itemID = entry.itemID
                local foreverTag = entry.itemID > 200000 and " |cffc084fc[F]|r" or ""
                row.nameFS:SetText(string.format("%s%s", d.name or ("Objeto #" .. entry.itemID), foreverTag))
                row.p10FS:SetText(self:FormatMoney(d.p10))
                row.schedFS:SetText(string.format("|cff22c55e%02dh|r -> |cfff59e0b%02dh|r", d.valleyH or 6, d.peakH or 21))
                row.flowFS:SetText(string.format("%s %.1f/h", self:GetVelocityShort(d.vel), d.soldH or 0))
                row.profitFS:SetText(self:FormatMoney(d.netProfit, true))
                local roiCol = (d.roi or 0) >= 25 and "|cff22c55e+" or ((d.roi or 0) > 0 and "|cff38bdf8+" or "|cffff5555")
                row.roiFS:SetText(string.format("%s%.1f%%|r", roiCol, d.roi or 0))
                row:Show()
            else
                row.itemID = nil
                row:Hide()
            end
        end

        radarPageFS:SetText(string.format("Hoja %d de %d  |cff94a3b8(%d objetos)|r", radarState.page, totalPages, total))
        radarCountLbl:SetText(string.format("|cff94a3b8Mostrando %d objetos|r", total))
        if radarState.page <= 1 then radarPrevBtn:Disable() else radarPrevBtn:Enable() end
        if radarState.page >= totalPages then radarNextBtn:Disable() else radarNextBtn:Enable() end
    end

    local function RefreshRadar()
        wipe(radarState.filtered)
        local cat = RADAR_CATEGORIES[radarState.catIndex]
        local q = string.lower(radarState.search or "")
        local playerFaction = UnitFactionGroup and UnitFactionGroup("player") or "Alliance"

        for i = 1, #self.sortedItemsList do
            local entry = self.sortedItemsList[i]
            local d = entry.data
            local okCat = (cat == "Todas") or (d.cat == cat)
            local okSearch = true
            if q ~= "" then
                local nameL = string.lower(d.name or "")
                okSearch = (string.find(nameL, q, 1, true) ~= nil) or (tostring(entry.itemID) == q)
            end
            local okGoblin = true
            if radarState.onlyGoblinArb then
                local myPrice = (playerFaction == "Horde") and (d.hP10 or 0) or (d.aP10 or 0)
                if myPrice <= 0 then myPrice = d.p10 or 0 end
                local gP10 = d.gP10 or 0
                local gNet = math.floor(gP10 * 0.85)
                okGoblin = (myPrice > 0 and gP10 > 0 and gNet > myPrice)
            end
            if okCat and okSearch and okGoblin then
                table.insert(radarState.filtered, entry)
            end
        end

        if radarState.onlyGoblinArb then
            table.sort(radarState.filtered, function(a, b)
                local myA = (playerFaction == "Horde") and (a.data.hP10 or a.data.p10 or 0) or (a.data.aP10 or a.data.p10 or 0)
                local myB = (playerFaction == "Horde") and (b.data.hP10 or b.data.p10 or 0) or (b.data.aP10 or b.data.p10 or 0)
                local profA = math.floor((a.data.gP10 or 0) * 0.85) - myA
                local profB = math.floor((b.data.gP10 or 0) * 0.85) - myB
                return profA > profB
            end)
        end

        RenderRadarPage()
    end

    radarSearchBox:SetScript("OnTextChanged", function(selfBox)
        local txt = selfBox:GetText() or ""
        if txt == "" then radarSearchHint:Show() else radarSearchHint:Hide() end
        radarState.search = txt
        radarState.page = 1
        RefreshRadar()
    end)
    radarCatBtn:SetScript("OnClick", function()
        radarState.catIndex = (radarState.catIndex % #RADAR_CATEGORIES) + 1
        radarCatBtn:SetText("Categoría: " .. RADAR_CATEGORIES[radarState.catIndex])
        radarState.page = 1
        RefreshRadar()
    end)
    goblinCB:SetScript("OnClick", function(selfBtn)
        radarState.onlyGoblinArb = selfBtn:GetChecked() and true or false
        radarState.page = 1
        RefreshRadar()
    end)
    radarPrevBtn:SetScript("OnClick", function()
        radarState.page = radarState.page - 1
        RenderRadarPage()
    end)
    radarNextBtn:SetScript("OnClick", function()
        radarState.page = radarState.page + 1
        RenderRadarPage()
    end)

    f.RefreshRadar = RefreshRadar

    -- =========================================================================
    -- PESTAÑA 2: LABORATORIO DE PROFESIONES (Flujo + ROI + 10 por hoja)
    -- =========================================================================
    local labPane = tabFrames[2]
    local labProfOptions = { "Mis Profesiones (Opciones)", "Todas" }
    for _, pName in ipairs(self.PROFESSIONS) do
        table.insert(labProfOptions, pName)
    end

    local labState = {
        page = 1,
        profIndex = 1,
        sortIndex = 1,
        search = "",
        onlyFast = false,
        onlyProfit = true,
        filtered = {},
    }

    local labSearchBox = CreateFrame("EditBox", nil, labPane, "InputBoxTemplate")
    labSearchBox:SetSize(195, 24)
    labSearchBox:SetPoint("TOPLEFT", labPane, "TOPLEFT", 16, -12)
    labSearchBox:SetAutoFocus(false)
    labSearchBox:SetMaxLetters(40)

    local labSearchHint = labPane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    labSearchHint:SetPoint("LEFT", labSearchBox, "LEFT", 6, 0)
    labSearchHint:SetText("Buscar receta/material...")

    local labProfBtn = CreateFrame("Button", nil, labPane, "UIPanelButtonTemplate")
    labProfBtn:SetSize(215, 24)
    labProfBtn:SetPoint("LEFT", labSearchBox, "RIGHT", 8, 0)
    labProfBtn:SetText("Prof: Mis Profesiones")

    local labSortBtn = CreateFrame("Button", nil, labPane, "UIPanelButtonTemplate")
    labSortBtn:SetSize(245, 24)
    labSortBtn:SetPoint("LEFT", labProfBtn, "RIGHT", 8, 0)
    labSortBtn:SetText(LAB_SORT_MODES[1].label)

    -- Segunda fila de filtros rápidos en Laboratorio
    local fastCB = CreateFrame("CheckButton", nil, labPane, "UICheckButtonTemplate")
    fastCB:SetPoint("TOPLEFT", labPane, "TOPLEFT", 12, -40)
    fastCB:SetSize(22, 22)
    local fastLbl = fastCB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fastLbl:SetPoint("LEFT", fastCB, "RIGHT", 2, 0)
    fastLbl:SetText("|cff22c55eSolo Venta Rápida (>=20/día)|r")

    local profitCB = CreateFrame("CheckButton", nil, labPane, "UICheckButtonTemplate")
    profitCB:SetPoint("LEFT", fastLbl, "RIGHT", 16, 0)
    profitCB:SetSize(22, 22)
    profitCB:SetChecked(true)
    local profitLbl = profitCB:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    profitLbl:SetPoint("LEFT", profitCB, "RIGHT", 2, 0)
    profitLbl:SetText("|cffffd100Solo Ganancia Positiva|r")

    local labCountLbl = labPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    labCountLbl:SetPoint("TOPRIGHT", labPane, "TOPRIGHT", -16, -45)

    -- Encabezados tabla Laboratorio
    local labHeaders = {
        { text = "Receta Oficial (Pasa el cursor para ver materiales)", x = 14 },
        { text = "Costo Mats", x = 285 },
        { text = "Venta Neta", x = 395 },
        { text = "Flujo Venta", x = 505 },
        { text = "Ganancia", x = 620 },
        { text = "ROI %", x = 730 },
    }
    for _, h in ipairs(labHeaders) do
        local fs = labPane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", labPane, "TOPLEFT", h.x, -68)
        fs:SetText("|cffffd100" .. h.text .. "|r")
    end

    local labRows = {}
    for i = 1, PAGE_SIZE do
        local row = CreateFrame("Button", nil, labPane, "BackdropTemplate")
        row:SetPoint("TOPLEFT", labPane, "TOPLEFT", 10, -86 - (i - 1) * 32)
        row:SetSize(792, 30)
        if row.SetBackdrop then
            row:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background" })
            row:SetBackdropColor(0.09, 0.13, 0.21, (i % 2 == 0) and 0.65 or 0.42)
        end

        row.nameFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.nameFS:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.nameFS:SetWidth(265)
        row.nameFS:SetJustifyH("LEFT")

        row.costFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.costFS:SetPoint("LEFT", row, "LEFT", 275, 0)
        row.costFS:SetWidth(105)
        row.costFS:SetJustifyH("LEFT")

        row.saleFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.saleFS:SetPoint("LEFT", row, "LEFT", 385, 0)
        row.saleFS:SetWidth(105)
        row.saleFS:SetJustifyH("LEFT")

        row.flowFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.flowFS:SetPoint("LEFT", row, "LEFT", 495, 0)
        row.flowFS:SetWidth(110)
        row.flowFS:SetJustifyH("LEFT")

        row.profitFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.profitFS:SetPoint("LEFT", row, "LEFT", 610, 0)
        row.profitFS:SetWidth(105)
        row.profitFS:SetJustifyH("LEFT")

        row.roiFS = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.roiFS:SetPoint("LEFT", row, "LEFT", 720, 0)
        row.roiFS:SetWidth(65)
        row.roiFS:SetJustifyH("RIGHT")

        row:SetScript("OnEnter", function(selfRow)
            if selfRow.SetBackdropColor then
                selfRow:SetBackdropColor(0.18, 0.24, 0.36, 0.92)
            end
            local rec = selfRow.recipe
            if rec then
                GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                if rec.outId then
                    GameTooltip:SetItemByID(rec.outId)
                else
                    GameTooltip:SetText(rec.name)
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(string.format("|cffffd100Materiales Requeridos (%s · Produce %dx):|r", rec.prof, rec.outQty or 1))
                if rec.reagents then
                    for j = 1, #rec.reagents do
                        local rg = rec.reagents[j]
                        local npcTag = rg.npc and " |cff38bdf8[NPC]|r" or ""
                        GameTooltip:AddDoubleLine(
                            string.format("  %dx %s%s", rg.qty or 1, rg.name or ("Objeto #" .. tostring(rg.id)), npcTag),
                            FMA:FormatMoney((rg.price or 0) * (rg.qty or 1)),
                            0.85, 0.85, 0.85, 1, 1, 1
                        )
                    end
                end
                if rec.ok and (rec.hProfit or 0) > 0 then
                    GameTooltip:AddDoubleLine(
                        "  |cff22c55eGanancia Estimada / Hora:|r",
                        FMA:FormatMoney(rec.hProfit, true),
                        0.85, 0.85, 0.85, 1, 1, 1
                    )
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(selfRow)
            if selfRow.SetBackdropColor then
                selfRow:SetBackdropColor(0.09, 0.13, 0.21, (i % 2 == 0) and 0.65 or 0.42)
            end
            GameTooltip:Hide()
        end)

        labRows[i] = row
    end

    -- Paginación Laboratorio
    local labPrevBtn = CreateFrame("Button", nil, labPane, "UIPanelButtonTemplate")
    labPrevBtn:SetSize(95, 24)
    labPrevBtn:SetPoint("BOTTOMLEFT", labPane, "BOTTOMLEFT", 14, 12)
    labPrevBtn:SetText("< Anterior")

    local labPageFS = labPane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    labPageFS:SetPoint("BOTTOM", labPane, "BOTTOM", 0, 18)

    local labNextBtn = CreateFrame("Button", nil, labPane, "UIPanelButtonTemplate")
    labNextBtn:SetSize(95, 24)
    labNextBtn:SetPoint("BOTTOMRIGHT", labPane, "BOTTOMRIGHT", -14, 12)
    labNextBtn:SetText("Siguiente >")

    local function RenderLabPage()
        local total = #labState.filtered
        local totalPages = math.max(1, math.ceil(total / PAGE_SIZE))
        if labState.page > totalPages then labState.page = totalPages end
        if labState.page < 1 then labState.page = 1 end

        local startIdx = (labState.page - 1) * PAGE_SIZE
        for i = 1, PAGE_SIZE do
            local row = labRows[i]
            local rec = labState.filtered[startIdx + i]
            if rec then
                row.recipe = rec
                local fTag = rec.forever and " |cffc084fc[F]|r" or ""
                row.nameFS:SetText(string.format("%s%s |cff94a3b8(%s)|r", rec.name, fTag, rec.prof))
                row.costFS:SetText(self:FormatMoney(rec.cost))
                row.saleFS:SetText(rec.sale > 0 and self:FormatMoney(rec.sale) or "|cff64748bSin AH|r")
                row.flowFS:SetText(string.format("%s %.1f/h", self:GetVelocityShort(rec.vel), rec.soldH or 0))
                row.profitFS:SetText(self:FormatMoney(rec.profit, true))
                if not rec.ok then
                    row.roiFS:SetText("|cff64748bN/A|r")
                else
                    local roiCol = (rec.roi or 0) > 0 and "|cff22c55e+" or "|cffff5555"
                    row.roiFS:SetText(string.format("%s%.1f%%|r", roiCol, rec.roi or 0))
                end
                row:Show()
            else
                row.recipe = nil
                row:Hide()
            end
        end

        labPageFS:SetText(string.format("Hoja %d de %d  |cff94a3b8(%d recetas)|r", labState.page, totalPages, total))
        labCountLbl:SetText(string.format("|cff94a3b8%d recetas encontradas|r", total))
        if labState.page <= 1 then labPrevBtn:Disable() else labPrevBtn:Enable() end
        if labState.page >= totalPages then labNextBtn:Disable() else labNextBtn:Enable() end
    end

    local function RefreshLab()
        wipe(labState.filtered)
        if not ForeverMarketData or not ForeverMarketData.recipes then
            RenderLabPage()
            return
        end

        local selProf = labProfOptions[labState.profIndex]
        local q = string.lower(labState.search or "")

        for i = 1, #ForeverMarketData.recipes do
            local rec = ForeverMarketData.recipes[i]
            local okProf = false
            if selProf == "Todas" then
                okProf = true
            elseif selProf == "Mis Profesiones (Opciones)" then
                okProf = self.settings.professions[rec.prof] and true or false
            else
                okProf = (rec.prof == selProf)
            end

            if okProf then
                local okFast = (not labState.onlyFast) or (rec.vel == "fast")
                local okProfit = (not labState.onlyProfit) or (rec.ok and (rec.profit or 0) > 0)
                local okSearch = true
                if q ~= "" then
                    local nameL = string.lower(rec.name or "")
                    okSearch = (string.find(nameL, q, 1, true) ~= nil)
                    if not okSearch and rec.reagents then
                        for j = 1, #rec.reagents do
                            if string.find(string.lower(rec.reagents[j].name or ""), q, 1, true) then
                                okSearch = true
                                break
                            end
                        end
                    end
                end

                if okFast and okProfit and okSearch then
                    table.insert(labState.filtered, rec)
                end
            end
        end

        local sortKey = LAB_SORT_MODES[labState.sortIndex].key
        table.sort(labState.filtered, function(a, b)
            if a.ok ~= b.ok then
                return a.ok and not b.ok
            end
            if sortKey == "opportunity" then
                if (a.score or 0) ~= (b.score or 0) then
                    return (a.score or 0) > (b.score or 0)
                end
                return (a.profit or 0) > (b.profit or 0)
            elseif sortKey == "sales_flow" then
                if (a.soldD or 0) ~= (b.soldD or 0) then
                    return (a.soldD or 0) > (b.soldD or 0)
                end
                return (a.roi or 0) > (b.roi or 0)
            elseif sortKey == "roi" then
                if (a.roi or 0) ~= (b.roi or 0) then
                    return (a.roi or 0) > (b.roi or 0)
                end
                return (a.soldD or 0) > (b.soldD or 0)
            elseif sortKey == "hourly_profit" then
                if (a.hProfit or 0) ~= (b.hProfit or 0) then
                    return (a.hProfit or 0) > (b.hProfit or 0)
                end
                return (a.profit or 0) > (b.profit or 0)
            else
                return (a.profit or 0) > (b.profit or 0)
            end
        end)

        RenderLabPage()
    end

    labSearchBox:SetScript("OnTextChanged", function(selfBox)
        local txt = selfBox:GetText() or ""
        if txt == "" then labSearchHint:Show() else labSearchHint:Hide() end
        labState.search = txt
        labState.page = 1
        RefreshLab()
    end)
    labProfBtn:SetScript("OnClick", function()
        labState.profIndex = (labState.profIndex % #labProfOptions) + 1
        local label = labProfOptions[labState.profIndex]
        if label == "Mis Profesiones (Opciones)" then
            labProfBtn:SetText("Prof: Mis Profesiones")
        else
            labProfBtn:SetText("Prof: " .. label)
        end
        labState.page = 1
        RefreshLab()
    end)
    labSortBtn:SetScript("OnClick", function()
        labState.sortIndex = (labState.sortIndex % #LAB_SORT_MODES) + 1
        labSortBtn:SetText(LAB_SORT_MODES[labState.sortIndex].label)
        labState.page = 1
        RefreshLab()
    end)
    fastCB:SetScript("OnClick", function(selfBtn)
        labState.onlyFast = selfBtn:GetChecked() and true or false
        labState.page = 1
        RefreshLab()
    end)
    profitCB:SetScript("OnClick", function(selfBtn)
        labState.onlyProfit = selfBtn:GetChecked() and true or false
        labState.page = 1
        RefreshLab()
    end)
    labPrevBtn:SetScript("OnClick", function()
        labState.page = labState.page - 1
        RenderLabPage()
    end)
    labNextBtn:SetScript("OnClick", function()
        labState.page = labState.page + 1
        RenderLabPage()
    end)

    f.RefreshLab = RefreshLab

    -- =========================================================================
    -- PESTAÑA 3: OPCIONES Y TOOLTIPS
    -- =========================================================================
    self:BuildOptionsContent(tabFrames[3])

    f.SelectTab = SelectTab
    self.mainFrame = f
    SelectTab(1)

    return f
end

function FMA:RefreshMainWindow()
    if not self.mainFrame or not self.mainFrame:IsShown() then
        return
    end
    if self.mainFrame.RefreshRadar then
        self.mainFrame.RefreshRadar()
    end
    if self.mainFrame.RefreshLab then
        self.mainFrame.RefreshLab()
    end
end

function FMA:ToggleMainWindow(tabIndex)
    local f = self:CreateMainWindow()
    if tabIndex then
        f.SelectTab(tabIndex)
        f:Show()
        return
    end
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        self:RefreshMainWindow()
    end
end

-- =============================================================================
-- Botón Arrastrable en el Minimapa
-- =============================================================================
function FMA:CreateMinimapButton()
    if self.minimapButton or not Minimap then
        return
    end

    local btn = CreateFrame("Button", "ForeverMarketAuditMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    local function UpdatePosition(angleDeg)
        local rad = math.rad(angleDeg or 215)
        local x = math.cos(rad) * 80
        local y = math.sin(rad) * 80
        btn:ClearAllPoints()
        btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end

    UpdatePosition(self.settings and self.settings.minimapAngle or 215)

    btn:SetScript("OnDragStart", function(selfBtn)
        selfBtn:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            if FMA.settings then
                FMA.settings.minimapAngle = angle
            end
            UpdatePosition(angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        selfBtn:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            FMA:ToggleMainWindow(3) -- Abre directo en Opciones
        else
            FMA:ToggleMainWindow()
        end
    end)

    btn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        GameTooltip:SetText("|cff00ccffForever Market Audit v2.0|r")
        GameTooltip:AddLine("Clic Izquierdo: Abrir Radar y Laboratorio", 1, 1, 1)
        GameTooltip:AddLine("Clic Derecho: Abrir Menú de Opciones", 0.8, 0.9, 1)
        GameTooltip:AddLine("Arrastrar: Mover botón en el minimapa", 0.6, 0.7, 0.8)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.minimapButton = btn
end
