-- =============================================================================
-- OptionsPanel.lua — Menú de Opciones Gráfico (Profesiones + Tooltips)
-- Integrado en la pestaña "3. Opciones" de /fma y en Esc -> Opciones -> AddOns
-- =============================================================================

local ADDON_NAME, FMA = ...

local function CreateCheckbox(parent, labelText, x, y, initialValue, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    cb:SetSize(24, 24)
    cb:SetChecked(initialValue and true or false)

    local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    lbl:SetText(labelText)
    cb.labelText = lbl

    cb:SetScript("OnClick", function(selfBtn)
        local checked = selfBtn:GetChecked() and true or false
        if onClick then
            onClick(checked)
        end
    end)

    return cb
end

local function CreateActionButton(parent, text, x, y, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    btn:SetSize(width, height)
    btn:SetText(text)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Construye el contenido completo de opciones dentro de un frame contenedor
function FMA:BuildOptionsContent(parent)
    if not self.settings then
        self:InitDB()
    end

    local profCheckboxes = {}
    local tooltipCheckboxes = {}
    local maxCraftButtons = {}

    -- Título Sección 1: Profesiones
    local titleProf = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleProf:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -14)
    titleProf:SetText("|cffffd1001. Profesiones a Analizar|r |cff94a3b8(Se usan en el Tooltip de materiales y en el Laboratorio)|r")

    -- Botones rápidos de profesiones
    local function RefreshAllControls()
        for pName, cb in pairs(profCheckboxes) do
            cb:SetChecked(self.settings.professions[pName] and true or false)
        end
        for key, cb in pairs(tooltipCheckboxes) do
            cb:SetChecked(self.settings[key] and true or false)
        end
        for val, btn in pairs(maxCraftButtons) do
            if self.settings.tooltipMaxCrafts == val then
                btn:Disable()
            else
                btn:Enable()
            end
        end
        if self.RefreshMainWindow then
            self:RefreshMainWindow()
        end
    end

    CreateActionButton(parent, "Detectar mis profesiones", 16, -38, 175, 22, function()
        local found = self:DetectCharacterProfessions()
        RefreshAllControls()
        if found > 0 then
            print(string.format("|cff00ccff[ForeverMarketAudit]|r Se detectaron y activaron %d profesiones de tu personaje.", found))
        else
            print("|cff00ccff[ForeverMarketAudit]|r No se detectaron profesiones aprendidas en este personaje.")
        end
    end)

    CreateActionButton(parent, "Marcar Todas", 200, -38, 110, 22, function()
        for _, pName in ipairs(self.PROFESSIONS) do
            self.settings.professions[pName] = true
        end
        RefreshAllControls()
    end)

    CreateActionButton(parent, "Desmarcar Todas", 318, -38, 125, 22, function()
        for _, pName in ipairs(self.PROFESSIONS) do
            self.settings.professions[pName] = false
        end
        RefreshAllControls()
    end)

    -- Grid 3 columnas x 4 filas para las 12 profesiones
    for idx, pName in ipairs(self.PROFESSIONS) do
        local col = (idx - 1) % 3
        local row = math.floor((idx - 1) / 3)
        local x = 16 + col * 205
        local y = -70 - row * 26
        local cb = CreateCheckbox(parent, pName, x, y, self.settings.professions[pName], function(checked)
            self.settings.professions[pName] = checked
            if self.RefreshMainWindow then
                self:RefreshMainWindow()
            end
        end)
        profCheckboxes[pName] = cb
    end

    -- Separador visual
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(0.25, 0.35, 0.5, 0.5)
    sep:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -184)
    sep:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, -184)
    sep:SetHeight(1)

    -- Título Sección 2: Opciones del Tooltip al pasar el cursor
    local titleTT = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleTT:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -196)
    titleTT:SetText("|cffffd1002. ¿Qué mostrar al pasar el cursor sobre un objeto (Tooltip)?|r")

    local tooltipOptions = {
        { key = "tooltipShowPrice", label = "Mostrar Precio en Subasta (Prioriza Escaneo EN VIVO + Suelo Real P10)" },
        { key = "tooltipShowCrossFaction", label = "Mostrar Comparador de 3 Subastas (Alianza vs. Horda vs. Goblins -15%)" },
        { key = "tooltipShowSalesFlow", label = "Mostrar Flujo de Ventas (Rápida / Media / Lenta + uds/hora y uds/día)" },
        { key = "tooltipShowSchedule", label = "Mostrar Horario Ideal (Hora Valle Compra / Hora Pico Venta y ROI)" },
        { key = "tooltipShowCrateAnalysis", label = "Mostrar Análisis de Cajones Arrebatados (Costo de llenado por cada opción)" },
        { key = "tooltipShowCraftsAsReagent", label = "Mostrar Posibles Crafteos cuando el objeto es un Material (según profesiones marcadas)" },
        { key = "tooltipShowCraftAsOutput", label = "Mostrar Costo de Crafteo vs. Compra Directa cuando el objeto es Crafteable" },
        { key = "tooltipOnlyProfitableCrafts", label = "Solo mostrar crafteos con Ganancia Positiva en el Tooltip" },
        { key = "tooltipShiftForCrafts", label = "Mostrar la lista de posibles crafteos únicamente al mantener la tecla SHIFT" },
    }

    for i, opt in ipairs(tooltipOptions) do
        local y = -214 - (i - 1) * 22
        local cb = CreateCheckbox(parent, opt.label, 16, y, self.settings[opt.key], function(checked)
            self.settings[opt.key] = checked
        end)
        tooltipCheckboxes[opt.key] = cb
    end

    -- Selector de máximo de crafteos en el Tooltip
    local maxLbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    maxLbl:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -422)
    maxLbl:SetText("Máximo de crafteos a listar en el Tooltip:")

    local choices = { 3, 5, 8 }
    for idx, val in ipairs(choices) do
        local btn = CreateActionButton(parent, tostring(val) .. " recetas", 250 + (idx - 1) * 84, -417, 78, 22, function()
            self.settings.tooltipMaxCrafts = val
            RefreshAllControls()
        end)
        maxCraftButtons[val] = btn
    end

    RefreshAllControls()

    parent.RefreshOptions = RefreshAllControls
end

-- Registrar también en el menú nativo de WoW (Esc -> Opciones -> AddOns)
function FMA:RegisterBlizzardOptions()
    if self._blizzOptionsRegistered then
        return
    end
    self._blizzOptionsRegistered = true

    local panel = CreateFrame("Frame", "ForeverMarketAuditBlizzOptions")
    panel.name = "Forever Market Audit"

    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    header:SetText("|cff00ccffForever Market Audit v2.0|r — Configuración de Profesiones y Tooltips")

    local contentHolder = CreateFrame("Frame", nil, panel)
    contentHolder:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -40)
    contentHolder:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    self:BuildOptionsContent(contentHolder)

    panel:SetScript("OnShow", function()
        if contentHolder.RefreshOptions then
            contentHolder.RefreshOptions()
        end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        self.blizzOptionsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
