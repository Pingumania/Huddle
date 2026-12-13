local ADDON_NAME, ns = ...

local STRINGS = {
	enUS = {
		RELOAD_NOTE = 'This only takes effect after a reload.',
		RELOAD_INSTRUCTION = 'Use /reload when you are done changing settings.',
		DEFAULTS_CONFIRM = 'Reset the settings on this page to their defaults?',
		COMBAT_BLOCKED = "Can't open settings this way in combat",
		COLOR_RESET_HINT = 'Right-click to reset to default.',
	},
}

local L = setmetatable({}, {
	__index = function(_, key)
		local strings = STRINGS[GetLocale()]
		return strings and strings[key] or STRINGS.enUS[key]
	end,
})

local PANEL_ART_PATH = 'Interface/AddOns/' .. ADDON_NAME .. '/Libs/Huddle/'

ns.ICON_UNDO = PANEL_ART_PATH .. 'common-icon-undo'
ns.ICON_COPY = PANEL_ART_PATH .. 'common-icon-copy'
ns.ICON_VISUAL = PANEL_ART_PATH .. 'common-icon-visual'

local RELOAD_ICON = '|TInterface/AddOns/' .. ADDON_NAME .. '/Libs/Huddle/reload-small:16:16:0:0:32:32:0:32:0:32:0:191:243|t'
local RELOAD_NOTE = L.RELOAD_NOTE

local reloadPopup = ADDON_NAME .. '_HUDDLE_RELOAD_REQUIRED'
local reloadRequired = {}
local reloadWarned

StaticPopupDialogs[reloadPopup] = {
	text = RELOAD_NOTE .. '|n|n' .. L.RELOAD_INSTRUCTION,
	button1 = OKAY,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

local defaultsPopup = ADDON_NAME .. '_HUDDLE_APPLY_DEFAULTS'

StaticPopupDialogs[defaultsPopup] = {
	text = L.DEFAULTS_CONFIRM,
	button1 = OKAY,
	button2 = CANCEL,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnAccept = function(_, applyDefaults)
		applyDefaults()
	end,
}

local function onSettingChanged(setting, value)
	ns:TriggerOptionCallback(setting.variableKey, value)

	if reloadRequired[setting.variableKey] and not reloadWarned then
		reloadWarned = true
		StaticPopup_Show(reloadPopup)
	end
end

local createCanvas
do
	local canvasMixin = {}
	function canvasMixin:SetDefaultsHandler(callback)
		local button = self:GetParent().Header.DefaultsButton
		button:Show()
		button:SetScript('OnClick', function()
			StaticPopup_Show(defaultsPopup, nil, nil, callback)
		end)
	end

	function createCanvas(name)
		local frame = CreateFrame('Frame')
		frame:Hide()

		frame.Header = ns:CreateSettingsHeader(frame, name or ADDON_NAME)
		function frame:OnRefresh()
			self.Header.ReloadButton:SetShown(next(reloadRequired) ~= nil)
		end

		local canvas = Mixin(CreateFrame('Frame', nil, frame), canvasMixin)
		canvas:SetPoint('BOTTOMLEFT', 0, 5)
		canvas:SetPoint('BOTTOMRIGHT', -12, 5)
		canvas:SetPoint('TOP', 0, -56)

		return frame, canvas
	end
end

local SLIDER_VALUE_LABEL = MinimalSliderWithSteppersMixin.Label.Right

local function formatCustom(fmt, value)
	return fmt:format(value)
end

local function defaultSliderFormatter(value)
	return value
end

local function resolveSliderFormatter(valueFormat)
	if type(valueFormat) == 'string' then
		return GenerateClosure(formatCustom, valueFormat)
	elseif type(valueFormat) == 'function' then
		return valueFormat
	end
	return defaultSliderFormatter
end

local SECTION_HEADER_HEIGHT = 30
local SECTION_BOTTOM_PADDING = 10
local SECTION_TOGGLE_INSET = 8
local SECTION_LABEL_GAP = 4
local SECTION_TOGGLE_SCALE = 0.75

local PREVIEW_HEIGHT = 195
local INPUT_WIDTH = 150
local INPUT_TOGGLE_GAP = 8

local settingsRegistry = {}

local function createSetting(category, savedvariable, info)
	ns:ArgCheck(info.key, 3, 'string')
	ns:ArgCheck(info.title, 3, 'string')
	ns:ArgCheck(info.type, 3, 'string')
	assert(info.default ~= nil, 'default must be set')

	ns.optionVariables = ns.optionVariables or {}
	ns.optionVariables[info.key] = savedvariable

	local title = info.title
	local tooltip = info.tooltip
	if info.requiresReload then
		reloadRequired[info.key] = true
		title = title .. ' ' .. RELOAD_ICON
		tooltip = tooltip and (tooltip .. '|n|n' .. RELOAD_NOTE) or RELOAD_NOTE
	end

	local uniqueKey = savedvariable .. '_' .. info.key
	local setting = Settings.RegisterAddOnSetting(category, uniqueKey, info.key, _G[savedvariable],
		type(info.default), title, info.default)

	settingsRegistry[info.key] = setting

	return setting, title, tooltip
end

local CANVAS_PAD_TOP = 10
local CANVAS_PAD_LEFT = 25
local CANVAS_SPACING = 9

local CANVAS_COLUMN_GAP = 8
local CANVAS_SCROLL_INSET = -15
local CANVAS_SCROLL_RIGHT = -20
local CANVAS_SCROLL_Y = -2
local CANVAS_CONTROL_SHIFT = 40
local CANVAS_LABEL_X = -85

local CANVAS_CONTROL_ANCHORS = {
	toggle = {key = 'Checkbox', x = -80, y = 0},
	toggleWithButton = {key = 'Checkbox', x = -80, y = 0},
	slider = {key = 'SliderWithSteppers', x = -80, y = 0},
	menu = {key = 'Control', x = -48, y = 3},
	color = {key = 'ColorSwatch', x = -73, y = 0},
	custom = {key = 'customControl', x = -48, y = 3},
	media = {key = 'customControl', x = -48, y = 3},
	input = {key = 'customControl', x = -43, y = 0},
	keybind = {key = 'customControl', x = -80, y = 0},
}

local function shiftCanvasControl(row, info)
	local anchor = CANVAS_CONTROL_ANCHORS[info.type]
	local control = anchor and row[anchor.key]
	if not control then
		return
	end

	if info.type == 'custom' and control.Slider then
		anchor = CANVAS_CONTROL_ANCHORS.slider
	end

	control:ClearAllPoints()
	control:SetPoint('LEFT', row, 'CENTER', anchor.x + CANVAS_CONTROL_SHIFT, anchor.y)

	row.Text:SetPoint('RIGHT', row, 'CENTER', CANVAS_LABEL_X + CANVAS_CONTROL_SHIFT, 0)
end

local CANVAS_TEMPLATES = {
	toggle = 'SettingsCheckboxControlTemplate',
	toggleWithButton = 'SettingsCheckboxWithButtonControlTemplate',
	slider = 'SettingsSliderControlTemplate',
	menu = 'SettingsDropdownControlTemplate',
	color = 'SettingsColorSwatchControlTemplate',
}

local CANVAS_TYPES = {colors = true, custom = true, description = true, input = true, keybind = true, media = true, preview = true, section = true, toggles = true}

local TOGGLES_GAP = 24
local COLORS_COLUMN_WIDTH = 110
local COLORS_LABEL_GAP = 4
local TOGGLES_INDENT = 21

local function needsCanvas(settings)
	for _, info in next, settings do
		if CANVAS_TYPES[info.type] then
			return true
		end
	end
end

local function templateHeight(template)
	local info = C_XMLUtil.GetTemplateInfo(template)
	return info and info.height or 26
end

local function initCanvasRow(row, initializer)
	row.GetElementData = function()
		return initializer
	end

	row:Init(initializer)

	return row
end

local function resolveLink(info)
	local value = info.requiresValue
	if value ~= nil and type(value) ~= 'table' then
		value = {value}
	end

	local link
	if info.requires then
		link = {key = info.requires, gated = true, indent = true, value = value}
	elseif info.gatedBy then
		link = {key = info.gatedBy, gated = true, value = value}
	elseif info.parent then
		link = {key = info.parent, indent = true}
	end

	if info.enabled then
		link = link or {}
		link.enabled = info.enabled
	end

	return link
end

local function isChainEnabled(links, settingsByKey, link)
	while link do
		if link.enabled and not link.enabled() then
			return false
		end

		if link.gated then
			local setting = settingsByKey[link.key]
			if not setting then
				return false
			end

			if link.value then
				if not tContains(link.value, setting:GetValue()) then
					return false
				end
			elseif not setting:GetValue() then
				return false
			end
		end

		link = links[link.key]
	end

	return true
end

local function createControlInitializer(setting, info, tooltip)
	if info.type == 'toggle' then
		return Settings.CreateCheckboxInitializer(setting, nil, tooltip)
	elseif info.type == 'toggleWithButton' then
		ns:ArgCheck(info.buttonText, 3, 'string')
		ns:ArgCheck(info.onClick, 3, 'function')

		local clickRequiresSet = false
		return CreateSettingsCheckboxWithButtonInitializer(setting, info.buttonText, info.onClick, nil,
			clickRequiresSet, tooltip)
	elseif info.type == 'slider' then
		ns:ArgCheck(info.minValue, 3, 'number')
		ns:ArgCheck(info.maxValue, 3, 'number')

		local options = Settings.CreateSliderOptions(info.minValue, info.maxValue, info.valueStep or 1)
		options:SetLabelFormatter(SLIDER_VALUE_LABEL, resolveSliderFormatter(info.valueFormat))

		return Settings.CreateSliderInitializer(setting, options, tooltip)
	elseif info.type == 'menu' then
		ns:ArgCheck(info.options, 3, 'table')

		local options = function()
			local container = Settings.CreateControlTextContainer()
			for _, option in next, info.options do
				container:Add(option.value, option.label)
			end
			return container:GetData()
		end

		return Settings.CreateDropdownInitializer(setting, options, tooltip)
	elseif info.type == 'color' then
		assert(#info.default == 8, 'color default must be an 8-character AARRGGBB hex string')

		return Settings.CreateColorSwatchInitializer(setting, nil, tooltip)
	end

	error('type is invalid')
end

local function registerSetting(category, savedvariable, info)
	local setting, _, tooltip = createSetting(category, savedvariable, info)

	local initializer = createControlInitializer(setting, info, tooltip)

	setting:SetValueChangedCallback(onSettingChanged)
	ns:TriggerOptionCallback(info.key, setting:GetValue())

	return initializer, setting
end

local function createExpandableSection(parent, info, relayout, data)
	local initializer = Settings.CreateElementInitializer('SettingsExpandableSectionTemplate', data)
	local row = CreateFrame('EventFrame', nil, parent, 'SettingsExpandableSectionTemplate')
	row.Button:SetPoint('TOPRIGHT', -6, 0)

	local body
	if info.createContent then
		body = info.createContent(row)
		body:SetParent(row)
		body:ClearAllPoints()
		body:SetPoint('TOPLEFT', 0, -SECTION_HEADER_HEIGHT)
		body:SetPoint('TOPRIGHT', 0, -SECTION_HEADER_HEIGHT)
	end

	function row:CalculateHeight()
		if not body or not data.expanded then
			return SECTION_HEADER_HEIGHT
		end

		return SECTION_HEADER_HEIGHT + body:GetHeight() + SECTION_BOTTOM_PADDING
	end

	function row:OnExpandedChanged(expanded)
		self.Button.Right:SetAtlas(expanded and 'Options_ListExpand_Right_Expanded' or 'Options_ListExpand_Right',
			TextureKitConstants.UseAtlasSize)

		if body then
			body:SetShown(expanded)
		end

		relayout()
	end

	initCanvasRow(row, initializer)
	row:SetHeight(row:CalculateHeight())
	row:OnExpandedChanged(data.expanded)

	if info.tooltip then
		row.Button:SetScript('OnEnter', function(self)
			SettingsTooltip:SetOwner(self, 'ANCHOR_RIGHT', -10, 0)
			Settings.InitTooltip(info.title, info.tooltip)
			SettingsTooltip:Show()
		end)

		row.Button:SetScript('OnLeave', function()
			SettingsTooltip:Hide()
		end)
	end

	return row, data
end

local function createCanvasSection(parent, info, relayout, cards)
	local data = {name = info.title, expanded = not not info.expanded}
	if not cards then
		return createExpandableSection(parent, info, relayout, data)
	end

	local card = ns:CreateSectionCard(parent, info.title, function(_, collapsed)
		data.expanded = not collapsed
		relayout()
	end)
	card.huddleCard = true

	if info.createContent then
		card.huddleBody = info.createContent(card.Body)
		card.huddleBody:SetParent(card.Body)
		card.huddleBody:ClearAllPoints()
		card.huddleBody:SetPoint('TOPLEFT')
		card.huddleBody:SetPoint('TOPRIGHT')
	end

	card:SetCollapsed(not data.expanded)

	if info.tooltip then
		card.Header:HookScript('OnEnter', function(self)
			SettingsTooltip:SetOwner(self, 'ANCHOR_RIGHT', -10, 0)
			Settings.InitTooltip(info.title, info.tooltip)
			SettingsTooltip:Show()
		end)

		card.Header:HookScript('OnLeave', function()
			SettingsTooltip:Hide()
		end)
	end

	return card, data
end

local DESCRIPTION_INSET = 7

local function createCanvasDescription(parent, info)
	local row = CreateFrame('Frame', nil, parent)

	row.huddleText = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
	row.huddleText:SetJustifyH('LEFT')
	row.huddleText:SetPoint('TOPLEFT', DESCRIPTION_INSET, 0)
	row.huddleText:SetTextColor(GRAY_FONT_COLOR:GetRGB())
	row.huddleText:SetText(info.title)

	row:SetHeight(1)

	return row
end

local function createCanvasPreview(parent, info)
	local row = CreateFrame('Frame', nil, parent)
	row:SetHeight(info.height or PREVIEW_HEIGHT)

	local border = row:CreateTexture(nil, 'BACKGROUND')
	border:SetAtlas('options_frame_child')
	border:SetPoint('TOPLEFT', 20, 0)
	border:SetPoint('BOTTOMRIGHT', -20, 0)

	local background = row:CreateTexture(nil, 'BACKGROUND', nil, 1)
	background:SetPoint('TOPLEFT', border, 'TOPLEFT', 3, -3)
	background:SetPoint('BOTTOMRIGHT', border, 'BOTTOMRIGHT', -3, 3)
	background:SetColorTexture(0, 0, 0, 0.3)

	if info.title then
		local label = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
		label:SetJustifyH('LEFT')
		label:SetPoint('TOPLEFT', border, 'TOPLEFT', 10, -10)
		label:SetText(info.title)
	end

	info.createPreview(row)

	return row
end

local function renderCanvasSettings(canvas, category, savedvariable, settings, style)
	local padLeft = style and style.padLeft or CANVAS_PAD_LEFT
	local padRight = style and style.padRight or 0
	local scroll = CreateFrame('ScrollFrame', nil, canvas)
	scroll:SetPoint('TOPLEFT', canvas:GetParent().Header, 'BOTTOMLEFT', CANVAS_SCROLL_INSET, CANVAS_SCROLL_Y)
	scroll:SetPoint('BOTTOMRIGHT', canvas:GetParent(), 'BOTTOMRIGHT', CANVAS_SCROLL_RIGHT, CANVAS_SCROLL_Y)
	scroll:EnableMouseWheel(true)

	local scrollBar = CreateFrame('EventFrame', nil, canvas, 'MinimalScrollBar')
	scrollBar:SetPoint('TOPLEFT', scroll, 'TOPRIGHT', 0, -4)
	scrollBar:SetPoint('BOTTOMLEFT', scroll, 'BOTTOMRIGHT', -1, 7)

	local content = CreateFrame('Frame', nil, scroll)
	content:SetSize(1, 1)
	scroll:SetScrollChild(content)
	local relayout

	scroll:SetScript('OnSizeChanged', function(_, width)
		content:SetWidth(width)
		relayout()
	end)

	ScrollUtil.InitScrollFrameWithScrollBar(scroll, scrollBar)

	local order = {}
	local controls = {}

	local function snapSwatches()
		for _, row in ipairs(controls) do
			if row.huddleSwatches and row:IsVisible() then
				for _, swatch in ipairs(row.huddleSwatches) do
					swatch:SetPoint('LEFT', row, 'CENTER', swatch.huddleX, swatch.huddleY)
					ns:SnapToPixelGrid(swatch)
				end
			end
		end
	end

	scroll:HookScript('OnShow', snapSwatches)
	scroll:HookScript('OnVerticalScroll', function(self, offset)
		local pixel = ns:PixelSize(self)
		local maximum = math.floor(self:GetVerticalScrollRange() / pixel) * pixel
		local rounded = math.min(Round(offset / pixel) * pixel, maximum)

		if math.abs(rounded - offset) > 0.001 then
			self:SetVerticalScroll(rounded)
		end
	end)
	local settingsByKey = {}
	local links = {}

	local function isRowVisible(row)
		return not (row.huddleSection and not row.huddleSection.expanded)
	end

	local function collectBlocks(visible)
		local blocks = {}
		local index = 1

		while index <= #visible do
			local row = visible[index]
			local block = {row, columns = row.huddleColumns}

			index = index + 1
			while index <= #visible and row.huddleExpandedState
				and visible[index].huddleSection == row.huddleExpandedState do
				block[#block + 1] = visible[index]
				index = index + 1
			end

			blocks[#blocks + 1] = block
		end

		return blocks
	end

	local function placeRow(row, x, y, columnWidth)
		row:ClearAllPoints()
		row:SetPoint('TOPLEFT', x, -y)

		if columnWidth then
			row:SetWidth(columnWidth)
		else
			row:SetPoint('TOPRIGHT', -padRight, -y)
		end
	end

	local function placeCard(block, x, y, columnWidth)
		local card = block[1]
		local height = 0

		placeRow(card, x, y, columnWidth)

		if card.huddleBody then
			height = card.huddleBody:GetHeight()
		end

		for index = 2, #block do
			local row = block[index]
			placeRow(row, x, y + card:GetBodyTop() + height, columnWidth)
			row:SetFrameLevel(card:GetFrameLevel() + 2)
			if row.Tooltip and row.Tooltip.HoverBackground then
				row.Tooltip.HoverBackground:SetAllPoints(row)
			end
			height = height + row:GetHeight() + (index < #block and CANVAS_SPACING or 0)
		end

		card:SetBodyHeight(height)

		return card:GetHeight()
	end

	local function placeBlock(block, x, y, columnWidth)
		if block[1].huddleCard then
			return placeCard(block, x, y, columnWidth)
		end

		local height = 0

		for _, row in ipairs(block) do
			placeRow(row, x, y + height, columnWidth)
			height = height + row:GetHeight() + CANVAS_SPACING
		end

		return height - CANVAS_SPACING
	end

	function relayout()
		local width = content:GetWidth() - padLeft - padRight
		local columnWidth = (width - CANVAS_COLUMN_GAP) / 2

		local visible = {}
		for _, row in ipairs(order) do
			local shown = isRowVisible(row)
			row:SetShown(shown)

			if shown then
				if row.huddleText and width > 0 then
					row.huddleText:SetWidth(width - DESCRIPTION_INSET)
					row:SetHeight(row.huddleText:GetStringHeight())
				end

				visible[#visible + 1] = row
			end
		end

		local columnOffsets = {CANVAS_PAD_TOP, CANVAS_PAD_TOP}
		local column = 1

		for _, block in ipairs(collectBlocks(visible)) do
			if columnWidth > 0 and block.columns == 2 then
				local x = padLeft + (column - 1) * (columnWidth + CANVAS_COLUMN_GAP)
				local height = placeBlock(block, x, columnOffsets[column], columnWidth)

				columnOffsets[column] = columnOffsets[column] + height + CANVAS_SPACING
				column = column == 1 and 2 or 1
			else
				local y = math.max(columnOffsets[1], columnOffsets[2])
				local height = placeBlock(block, padLeft, y)

				columnOffsets[1] = y + height + CANVAS_SPACING
				columnOffsets[2] = columnOffsets[1]
				column = 1
			end
		end

		local offset = math.max(columnOffsets[1], columnOffsets[2]) - CANVAS_SPACING + CANVAS_PAD_TOP
		content:SetHeight(math.max(offset, 1))
		scrollBar:SetShown(content:GetHeight() > scroll:GetHeight() + 1)
		snapSwatches()
	end

	local function isLinkEnabled(link)
		return isChainEnabled(links, settingsByKey, link)
	end

	local function evaluate()
		for _, row in ipairs(controls) do
			if isRowVisible(row) then
				row:EvaluateState()
			end
		end
	end

	local function onSectionToggled()
		relayout()
		evaluate()
	end

	local defaults = {}
	local customDefaults = {}

	local function applyLink(initializer, link)
		if not link then
			return
		end

		initializer:AddModifyPredicate(function()
			return isLinkEnabled(link)
		end)

		if link.indent then
			initializer:Indent()
		end
	end

	local function createElementRow(info, link)
		local initializer = Settings.CreateElementInitializer('SettingsListElementTemplate',
			{name = info.title or '', tooltip = info.tooltip})
		applyLink(initializer, link)

		local row = CreateFrame('Frame', nil, content, 'SettingsListElementTemplate')
		row:SetHeight(templateHeight('SettingsCheckboxControlTemplate'))
		row.cbrHandles = Settings.CreateCallbackHandleContainer()

		return row, initializer
	end

	local function bindSetting(key, setting, checkbox)
		defaults[#defaults + 1] = setting

		setting:SetValueChangedCallback(function(changed, value)
			onSettingChanged(changed, value)

			if checkbox then
				checkbox:SetValue(value)
			end

			evaluate()
		end)

		ns:TriggerOptionCallback(key, setting:GetValue())
	end

	local function createCustomRow(info, createControl)
		local link = resolveLink(info)
		local row, initializer = createElementRow(info, link)

		function row:EvaluateState()
			local enabled = isLinkEnabled(link)
			self:DisplayEnabled(enabled)

			if not self.customControl then
				return
			end

			if self.customControl.SetEnabled then
				self.customControl:SetEnabled(enabled)
			else
				self.customControl:SetAlpha(enabled and 1 or 0.4)
			end
		end

		initCanvasRow(row, initializer)

		row.customControl = createControl(row)
		shiftCanvasControl(row, info)

		if row.customControl.SetTooltipFunc then
			row.customControl:SetTooltipFunc(GenerateClosure(Settings.InitTooltip, info.title, info.tooltip))
		end
		controls[#controls + 1] = row

		return row
	end

	local function addRow(info, section)
		local row, sectionState

		if info.type == 'header' then
			row = CreateFrame('Frame', nil, content, 'SettingsListSectionHeaderTemplate')
			row:SetHeight(templateHeight('SettingsListSectionHeaderTemplate'))
			initCanvasRow(row, CreateSettingsListSectionHeaderInitializer(info.title, info.tooltip))
		elseif info.type == 'description' then
			ns:ArgCheck(info.title, 3, 'string')

			row = createCanvasDescription(content, info)
		elseif info.type == 'preview' then
			ns:ArgCheck(info.createPreview, 3, 'function')

			row = createCanvasPreview(content, info)

			if info.onDefaults then
				customDefaults[#customDefaults + 1] = info.onDefaults
			end
		elseif info.type == 'section' then
			ns:ArgCheck(info.title, 3, 'string')
			assert(info.createContent or info.settings, 'a section needs either createContent or settings')

			row, sectionState = createCanvasSection(content, info, onSectionToggled, style and style.cards)

			if info.key then
				local setting = createSetting(category, savedvariable, {
					key = info.key,
					title = info.title,
					type = 'toggle',
					default = info.default,
				})

				settingsByKey[info.key] = setting

				local header = row.Button or row.Header
				local label = row.Button and row.Button.Text or row.Title
				local checkbox = CreateFrame('CheckButton', nil, row, 'SettingsCheckboxTemplate')
				checkbox:SetScale(SECTION_TOGGLE_SCALE)
				checkbox:SetPoint('LEFT', header, 'LEFT', SECTION_TOGGLE_INSET, row.Button and 2 or 0)
				checkbox:SetFrameLevel(header:GetFrameLevel() + 1)

				label:ClearAllPoints()
				label:SetPoint('LEFT', checkbox, 'RIGHT', SECTION_LABEL_GAP, 0)

				checkbox:Init(setting:GetValue())
				checkbox:RegisterCallback('OnValueChanged', function(_, value)
					setting:SetValue(not not value)
				end, checkbox)

				bindSetting(info.key, setting, checkbox)
			end

			if info.onDefaults then
				customDefaults[#customDefaults + 1] = info.onDefaults
			end
		elseif info.type == 'custom' then
			ns:ArgCheck(info.title, 3, 'string')
			ns:ArgCheck(info.createControl, 3, 'function')

			row = createCustomRow(info, info.createControl)

			if info.onDefaults then
				customDefaults[#customDefaults + 1] = info.onDefaults
			end
		elseif info.type == 'media' then
			ns:ArgCheck(info.mediaType, 3, 'string')

			local setting = createSetting(category, savedvariable, info)
			links[info.key] = resolveLink(info)
			settingsByKey[info.key] = setting

			row = createCustomRow(info, function(rowFrame)
				return ns:CreateMediaDropdown(rowFrame, info.mediaType, function()
					return setting:GetValue()
				end, function(value)
					setting:SetValue(value)
				end)
			end)

			bindSetting(info.key, setting)
		elseif info.type == 'keybind' then
			ns:ArgCheck(info.binding, 3, 'string')

			row = createCustomRow(info, function(rowFrame)
				return ns:CreateKeybindButton(rowFrame, info.binding)
			end)
		elseif info.type == 'input' then
			local setting = createSetting(category, savedvariable, info)
			local link = resolveLink(info)
			links[info.key] = link
			settingsByKey[info.key] = setting

			local toggleSetting
			if info.toggleKey then
				toggleSetting = createSetting(category, savedvariable,
					{key = info.toggleKey, type = 'toggle', title = info.title, default = not not info.toggleDefault})
				links[info.toggleKey] = link
				settingsByKey[info.toggleKey] = toggleSetting
			end

			row = createCustomRow(info, function(rowFrame)
				local editBox = ns:CreateEditBox(rowFrame, function()
					return setting:GetValue()
				end, function(value)
					setting:SetValue(value)
				end, true)
				editBox:SetWidth(INPUT_WIDTH)
				return editBox
			end)

			if toggleSetting then
				local checkbox = CreateFrame('CheckButton', nil, row, 'SettingsCheckboxTemplate')
				checkbox:SetFrameLevel(row.Tooltip:GetFrameLevel() + 1)
				checkbox:Init(toggleSetting:GetValue())
				checkbox:RegisterCallback('OnValueChanged', function(_, value)
					toggleSetting:SetValue(not not value)
				end, checkbox)
				checkbox:SetPoint('LEFT', row, 'CENTER',
					CANVAS_CONTROL_ANCHORS.toggle.x + CANVAS_CONTROL_SHIFT, CANVAS_CONTROL_ANCHORS.toggle.y)

				row.customControl:ClearAllPoints()
				row.customControl:SetPoint('LEFT', checkbox, 'RIGHT', INPUT_TOGGLE_GAP, 0)
				row.huddleToggle = checkbox

				bindSetting(info.toggleKey, toggleSetting, checkbox)
			end

			local evaluateState = row.EvaluateState
			function row:EvaluateState()
				evaluateState(self)

				if self.huddleToggle then
					local enabled = isLinkEnabled(link)
					self.huddleToggle:SetEnabled(enabled)
					self.customControl:SetEnabled(enabled and toggleSetting:GetValue())
				end

				if not (self.customControl:HasFocus() or self.customControl.SaveButton:IsShown()) then
					self.customControl:Refresh()
				end
			end

			bindSetting(info.key, setting)
		elseif info.type == 'toggles' then
			ns:ArgCheck(info.settings, 3, 'table')

			local link = resolveLink(info)
			local initializer
			row, initializer = createElementRow(info, link)

			initCanvasRow(row, initializer)

			row.huddleToggles = {}

			local previous
			for _, entry in ipairs(info.settings) do
				local setting = createSetting(category, savedvariable, entry)
				links[entry.key] = link
				settingsByKey[entry.key] = setting

				local checkbox = CreateFrame('CheckButton', nil, row, 'SettingsCheckboxTemplate')
				checkbox:SetFrameLevel(row.Tooltip:GetFrameLevel() + 1)
				checkbox:Init(setting:GetValue())
				checkbox:RegisterCallback('OnValueChanged', function(_, value)
					setting:SetValue(not not value)
				end, checkbox)

				checkbox.Text = checkbox:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
				checkbox.Text:SetPoint('LEFT', checkbox, 'RIGHT', 2, 0)
				checkbox.Text:SetText(entry.title)

				if previous then
					checkbox:SetPoint('LEFT', previous.Text, 'RIGHT', TOGGLES_GAP, 0)
				elseif info.title then
					checkbox:SetPoint('LEFT', row, 'CENTER',
						CANVAS_CONTROL_ANCHORS.toggle.x + CANVAS_CONTROL_SHIFT, CANVAS_CONTROL_ANCHORS.toggle.y)
				else
					checkbox:SetPoint('LEFT', row, 'LEFT', TOGGLES_INDENT, CANVAS_CONTROL_ANCHORS.toggle.y)
				end

				bindSetting(entry.key, setting, checkbox)

				row.huddleToggles[#row.huddleToggles + 1] = checkbox
				previous = checkbox
			end

			row.Text:SetPoint('RIGHT', row, 'CENTER', CANVAS_LABEL_X + CANVAS_CONTROL_SHIFT, 0)

			function row:EvaluateState()
				local enabled = isLinkEnabled(link)
				self:DisplayEnabled(enabled)

				for _, checkbox in ipairs(self.huddleToggles) do
					checkbox:SetEnabled(enabled)
					checkbox.Text:SetTextColor((enabled and NORMAL_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
				end
			end

			controls[#controls + 1] = row
		elseif info.type == 'colors' then
			ns:ArgCheck(info.settings, 3, 'table')

			local link = resolveLink(info)
			local initializer
			row, initializer = createElementRow(info, link)

			initCanvasRow(row, initializer)

			row.huddleSwatches = {}

			for index, entry in ipairs(info.settings) do
				assert(#entry.default == 8, 'color default must be an 8-character AARRGGBB hex string')

				local setting = createSetting(category, savedvariable,
					{key = entry.key, type = 'color', title = entry.title, default = entry.default})
				links[entry.key] = link
				settingsByKey[entry.key] = setting

				local swatch = ns:CreateColorSwatch(row, function()
					return CreateColorFromHexString(setting:GetValue()):GetRGBA()
				end, function(r, g, b, a)
					local red, green, blue, alpha = CreateColor(r, g, b, a or 1):GetRGBAAsBytes()
					setting:SetValue(('%.2x%.2x%.2x%.2x'):format(alpha, red, green, blue))
				end, entry.hasOpacity)
				swatch:SetFrameLevel(row.Tooltip:GetFrameLevel() + 1)
				swatch:RegisterForClicks('LeftButtonUp', 'RightButtonUp')

				local openPicker = swatch:GetScript('OnClick')
				swatch:SetScript('OnClick', function(self, button)
					if button == 'RightButton' then
						setting:SetValueToDefault()
					else
						openPicker(self, button)
					end
				end)

				swatch:HookScript('OnEnter', function(self)
					GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
					GameTooltip:SetText(entry.title)
					GameTooltip:AddLine(L.COLOR_RESET_HINT, HIGHLIGHT_FONT_COLOR:GetRGB())
					GameTooltip:Show()
				end)
				swatch:HookScript('OnLeave', GameTooltip_Hide)

				swatch.huddleX = CANVAS_CONTROL_ANCHORS.toggle.x + CANVAS_CONTROL_SHIFT + (index - 1) * COLORS_COLUMN_WIDTH
				swatch.huddleY = CANVAS_CONTROL_ANCHORS.toggle.y
				swatch:SetPoint('LEFT', row, 'CENTER', swatch.huddleX, swatch.huddleY)

				swatch.Text = row:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
				swatch.Text:SetPoint('LEFT', swatch, 'RIGHT', COLORS_LABEL_GAP, 0)
				swatch.Text:SetText(entry.title)

				bindSetting(entry.key, setting)

				row.huddleSwatches[#row.huddleSwatches + 1] = swatch
			end

			row.Text:SetPoint('RIGHT', row, 'CENTER', CANVAS_LABEL_X + CANVAS_CONTROL_SHIFT, 0)

			function row:EvaluateState()
				local enabled = isLinkEnabled(link)
				self:DisplayEnabled(enabled)

				for _, swatch in ipairs(self.huddleSwatches) do
					swatch:SetEnabled(enabled)
					swatch:SetAlpha(enabled and 1 or 0.4)
					swatch.Text:SetTextColor((enabled and NORMAL_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
					swatch:Refresh()
				end
			end

			controls[#controls + 1] = row
		else
			local setting, _, tooltip = createSetting(category, savedvariable, info)
			local link = resolveLink(info)
			links[info.key] = link
			settingsByKey[info.key] = setting

			local initializer = createControlInitializer(setting, info, tooltip)
			applyLink(initializer, link)

			row = CreateFrame('Frame', nil, content, CANVAS_TEMPLATES[info.type])
			row:SetHeight(templateHeight(CANVAS_TEMPLATES[info.type]))
			initCanvasRow(row, initializer)
			controls[#controls + 1] = row

			if info.buttonWidth then
				row.Button:SetWidth(info.buttonWidth)
			end

			shiftCanvasControl(row, info)

			bindSetting(info.key, setting)
		end

		if row then
			row.huddleSection = section
			row.huddleColumns = info.columns
			row.huddleExpandedState = sectionState
			order[#order + 1] = row
		end

		return row, sectionState
	end

	for _, info in ipairs(settings) do
		if info.type == 'section' and info.settings then
			local _, state = addRow(info)

			for _, child in ipairs(info.settings) do
				if info.key and not child.requires and not child.gatedBy then
					child.gatedBy = info.key
				end

				addRow(child, state)
			end
		else
			addRow(info)
		end
	end

	if #defaults > 0 or #customDefaults > 0 then
		local function applyDefaults()
			for _, setting in ipairs(defaults) do
				setting:SetValueToDefault()
			end

			for _, onDefaults in ipairs(customDefaults) do
				onDefaults()
			end

			for _, row in ipairs(controls) do
				if row.customControl and row.customControl.GenerateMenu then
					row.customControl:GenerateMenu()
				end
			end

			evaluate()
		end

		canvas:SetDefaultsHandler(applyDefaults)
	end

	relayout()
	evaluate()
end

local function visibleSettings(settings)
	local visible = {}
	for _, info in ipairs(settings) do
		if not info.hidden then
			if info.settings then
				info.settings = visibleSettings(info.settings)
			end

			visible[#visible + 1] = info
		end
	end

	return visible
end

local function findSubSettings(children, name)
	for _, info in ipairs(children) do
		if info.name == name then
			return info
		end
	end
end

local function registerSettingsList(category, layout, savedvariable, settings)
	local keys = {}
	local initializers = {}
	local settingsByKey = {}
	local links = {}
	for index, info in ipairs(settings) do
		if info.type == 'header' then
			layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(info.title, info.tooltip))
		else
			local initializer, setting = registerSetting(category, savedvariable, info)
			if initializer then
				layout:AddInitializer(initializer)
			end

			keys[info.key] = index
			initializers[info.key] = initializer
			settingsByKey[info.key] = setting
			links[info.key] = resolveLink(info)
		end
	end
	return keys, initializers, links, settingsByKey
end

local function applyDependencies(settings, keys, initializers, links, settingsByKey)
	for key, link in next, links do
		assert(not link.key or keys[link.key], string.format("setting '%s' can't depend on invalid setting '%s'", key, link.key))

		if link.gated and link.value == nil then
			assert(settings[keys[link.key]].type == 'toggle', string.format("setting '%s' can't depend on a non-toggle setting", key))
		end

		local steps = 0
		local ancestor = links[link.key]
		while ancestor do
			steps = steps + 1
			assert(steps <= 16, string.format("setting '%s' has a circular dependency", key))
			ancestor = links[ancestor.key]
		end
	end

	for key, link in next, links do
		local initializer = initializers[key]

		local predicate = function()
			return isChainEnabled(links, settingsByKey, links[key])
		end

		local ancestor = link
		if link.indent then
			initializer:SetParentInitializer(initializers[link.key], predicate)
			ancestor = links[link.key]
		else
			initializer:AddModifyPredicate(predicate)
		end

		while ancestor do
			local setting = settingsByKey[ancestor.key]
			if setting then
				initializer:AddEvaluateStateCVar(setting:GetVariable())
			end

			ancestor = links[ancestor.key]
		end
	end
end

local function whenLoaded(callback)
	local _, isReady = C_AddOns.IsAddOnLoaded(ADDON_NAME)
	if isReady then
		callback()
	else
		ns:RegisterEvent('ADDON_LOADED', function(_, name)
			if name == ADDON_NAME then
				callback()
				return true -- unregister
			end
		end)
	end
end

local settingsCategoryID
local function registerSettings(savedvariable, settings)
	local categoryName = C_AddOns.GetAddOnMetadata(ADDON_NAME, 'Title')

	local category, layout, canvas
	if needsCanvas(settings) then
		local frame
		frame, canvas = createCanvas()
		category = Settings.RegisterCanvasLayoutCategory(frame, categoryName)
	else
		category, layout = Settings.RegisterVerticalLayoutCategory(categoryName)
	end

	Settings.RegisterAddOnCategory(category)
	settingsCategoryID = category:GetID()

	if not _G[savedvariable] then
		_G[savedvariable] = {}
	end

	if canvas then
		renderCanvasSettings(canvas, category, savedvariable, settings)
	else
		local keys, initializers, links, settingsByKey = registerSettingsList(category, layout, savedvariable, settings)
		applyDependencies(settings, keys, initializers, links, settingsByKey)
	end

	if ns.settingsChildren then
		for _, info in ipairs(ns.settingsChildren) do
			if info.settings then
				if needsCanvas(info.settings) then
					local childFrame, childCanvas = createCanvas(info.name)
					local child = Settings.RegisterCanvasLayoutSubcategory(category, childFrame, info.name)
					renderCanvasSettings(childCanvas, child, savedvariable, info.settings)
				else
					local child, childLayout = Settings.RegisterVerticalLayoutSubcategory(category, info.name)
					local childKeys, childInitializers, childLinks, childSettings =
						registerSettingsList(child, childLayout, savedvariable, info.settings)
					applyDependencies(info.settings, childKeys, childInitializers, childLinks, childSettings)
				end
			elseif info.callback then
				local frame, canvas = createCanvas(info.name)
				Settings.RegisterCanvasLayoutSubcategory(category, frame, info.name)

				local shown
				SettingsPanel:HookScript('OnShow', function()
					if not shown then
						info.callback(canvas)
						shown = true
					end
				end)
			end
		end
	end
end

--[[ namespace:RegisterSettings(_savedvariables_, _settings_) ![](https://img.shields.io/badge/function-blue)
Registers a set of `settings` with the interface options panel.
The values will be stored by the `settings`' objects' `key` in `savedvariables`.

Should be used with the options methods below.

A panel containing a `custom`, `section` or `preview` object is drawn on a canvas of our own instead
of in Blizzard's settings list, because an addon cannot add a row to that list without tainting it.
Such a panel does not take part in the settings search.

Usage:
```lua
ns:RegisterSettings('MyAddOnDB', {
	{
		key = 'myToggle',
		type = 'toggle',
		title = 'My Toggle',
		tooltip = 'Longer description of the toggle in a tooltip',
		default = false,
	},
	{
		key = 'myToggleWithButton',
		type = 'toggleWithButton', -- a checkbox with a button beside it, on one row
		title = 'My Toggle',
		default = false,
		buttonText = 'Sample',
		buttonWidth = 100, -- (optional) the template's own width is 200
		onClick = function() end, -- the button stays clickable while the toggle is off
	},
	{
		key = 'mySlider',
		type = 'slider',
		title = 'My Slider',
		tooltip = 'Longer description of the slider in a tooltip',
		default = 0.5,
		minValue = 0.1,
		maxValue = 1.0,
		valueStep = 0.01, -- (optional) step value, defaults to 1
		valueFormat = formatter, -- (optional) callback function or a string for string.format
		requires = 'myToggle', -- (optional) dependency on another setting (must be a "toggle", unless requiresValue is set)
	},
	{
		key = 'myMenu',
		type = 'menu',
		title = 'My Menu',
		tooltip = 'Longer description of the menu in a tooltip',
		default = 'key1',
		options = {
			{value = 'key1', label = 'First option'},
			{value = 'key2', label = 'Second option'},
			{value = 'key3', label = 'Third option'},
		},
		parent = 'mySlider', -- (optional) set another setting as its parent (indents this setting)
		gatedBy = 'myToggle', -- (optional) like "requires", but without indenting this setting
		requiresValue = 'key1', -- (optional) with requires/gatedBy, enabled only while that setting has this value, or one of a list of values; any setting type
		enabled = function() return true end, -- (optional) disables this setting while it returns false; any setting type
	},
	{
		key = 'myColor',
		type = 'color',
		title = 'My Color',
		tooltip = 'Longer description of the color in a tooltip',
		default = 'ffff00ff', -- "AARRGGBB" format
		requiresReload = true, -- (optional) marks the row and warns once per session when changed
		hidden = not C_Intl, -- (optional) leaves this entry out, for entries a client does not support
	},
	{
		key = 'myFont',
		type = 'media', -- a LibSharedMedia-3.0 dropdown, see namespace:CreateMediaDropdown
		mediaType = 'font', -- 'font', 'statusbar', 'border' or 'sound'
		title = 'My Font',
		default = 'Friz Quadrata TT',
	},
	{
		key = 'myText',
		type = 'input', -- a single-line text field, see namespace:CreateEditBox
		title = 'My Text',
		default = '',
		toggleKey = 'useMyText', -- (optional) a checkbox in front of the field; the field is only editable while checked
		toggleDefault = false, -- (optional) default of the toggleKey setting
	},
	{
		type = 'keybind', -- a key binding button, see namespace:CreateKeybindButton
		binding = 'CLICK MyAddOnButton:LeftButton', -- the binding action, as named in Bindings.xml
		title = 'My Binding',
	},
	{
		type = 'header',
		title = 'A Section Header',
		tooltip = 'Optional tooltip for the header', -- (optional)
	},
	{
		type = 'description',
		title = 'A paragraph of explanatory text, wrapped to the width of the panel.',
	},
	{
		type = 'custom',
		title = 'A Custom Row',
		tooltip = 'Optional tooltip', -- (optional)
		requires = 'myToggle', -- (optional) same dependency handling as a keyed setting
		onDefaults = function() end, -- (optional) the row owns its value, so it resets it itself
		createControl = function(rowFrame) -- a SettingsListElementTemplate row; rowFrame.Text is its label
			return ns:CreateToggle(rowFrame, '', getValue, setValue) -- any frame; anchored to the row's right side
		end,
	},
	{
		-- several color swatches sharing one row, in fixed columns so swatches line up across rows
		type = 'colors',
		title = 'My Colors',
		requires = 'myToggle', -- (optional) same dependency handling as a keyed setting
		-- left-click opens the color picker, right-click resets that one color to its default
		settings = {
			{key = 'myColorA', title = 'First', default = 'ffff0000'},
			{key = 'myColorB', title = 'Second', default = 'ff00ff00', hasOpacity = true}, -- (optional) opacity slider
		},
	},
	{
		-- several checkboxes sharing one row. The first sits exactly where a lone 'toggle' would,
		-- each one after it follows the previous label. Every entry is a real setting with its own
		-- key and default; the row's own requires/gatedBy gates all of them together
		type = 'toggles',
		title = 'A Shared Row', -- (optional) the row's label, on the left like any other row
		tooltip = 'Optional tooltip', -- (optional)
		requires = 'myToggle', -- (optional) same dependency handling as a keyed setting
		settings = {
			{key = 'myFirstToggle', type = 'toggle', title = 'First', default = false},
			{key = 'mySecondToggle', type = 'toggle', title = 'Second', default = false},
		},
	},
	{
		type = 'section',
		title = 'A Collapsible Section',
		tooltip = 'Optional tooltip, shown over the header bar', -- (optional)
		expanded = false, -- (optional) defaults to false, so sections start collapsed
		onDefaults = function() end, -- (optional) the section owns its values, so it resets them itself
		createContent = function(section) -- draws its own content, which the section grows to fit
			local content = CreateFrame('Frame', nil, section)
			content:SetHeight(80) -- the height is read back to size the expanded section
			return content
		end,
	},
	{
		type = 'section',
		title = 'A Collapsible Group',
		expanded = false,
		-- instead of createContent, a section can group settings. They stay ordinary rows of this
		-- panel, keeping their dependencies and defaults, and collapsing only hides them
		settings = {
			{key = 'myGroupedToggle', type = 'toggle', title = 'Grouped', default = false},
		},
	},
	{
		-- giving a section a key puts a toggle on the header bar itself, so the whole group reads
		-- as one line while collapsed. It gates every setting inside it that does not already
		-- depend on something more specific
		type = 'section',
		title = 'A Collapsible Group With A Toggle',
		key = 'myGroupToggle',
		default = false,
		expanded = false,
		columns = 2, -- (optional) pack with the next collapsed 2-column row, half width each
		settings = {
			{key = 'myGatedToggle', type = 'toggle', title = 'Gated', default = false},
		},
	},
	{
		type = 'preview',
		title = 'PREVIEW', -- (optional) label drawn inside the box, defaults to PREVIEW
		height = 195, -- (optional) row height, defaults to 195
		onDefaults = function() end, -- (optional) the row owns its values, so it resets them itself
		createPreview = function(panel) -- called once per physical row frame (rows get recycled)
			local preview = CreateFrame('Frame', nil, panel)
			preview:SetPoint('CENTER')
			preview:SetSize(200, 100)
			return preview
		end,
	},
})
```
--]]
function ns:RegisterSettings(savedvariable, settings)
	ns:ArgCheck(savedvariable, 1, 'string')
	ns:ArgCheck(settings, 2, 'table')

	if not self.settingsChildren then
		self.settingsChildren = {}
	end

	settings = visibleSettings(settings)

	whenLoaded(function()
		registerSettings(savedvariable, settings)
	end)
end

--[[ namespace:RegisterSettingsWindow(_savedvariable_, _settings_[, _width_][, _height_]) ![](https://img.shields.io/badge/function-blue)
Like `namespace:RegisterSettings`, but draws the `settings` in a standalone movable window instead of
Blizzard's settings panel. The settings panel keeps an entry with a button that opens the window, and
`namespace:OpenSettings()` toggles the window.

The `settings` are identical to that of `namespace:RegisterSettings`.
--]]
local HEADER_HEIGHT = 50
local HEADER_TITLE_X, HEADER_TITLE_Y = 7, -22
local HEADER_BUTTON_X, HEADER_BUTTON_Y = -36, -16
local HEADER_BUTTON_WIDTH, HEADER_BUTTON_HEIGHT = 96, 22
local HEADER_BUTTON_GAP = 4

local WINDOW = {
	width = 640,
	height = 560,
	insetX = 8,
	insetTop = 24,
	insetBottom = 6,
	buttonWidth = 200,
	buttonHeight = 22,
	buttonY = -70,
	padLeft = 27,
	padRight = 8,
	titleInset = 12,
}

local settingsHandler
function ns:RegisterSettingsWindow(savedvariable, settings, width, height)
	ns:ArgCheck(savedvariable, 1, 'string')
	ns:ArgCheck(settings, 2, 'table')

	settings = visibleSettings(settings)

	whenLoaded(function()
		local title = C_AddOns.GetAddOnMetadata(ADDON_NAME, 'Title')

		local window = CreateFrame('Frame', ADDON_NAME .. 'SettingsWindow', UIParent, 'DefaultPanelFlatTemplate')
		window:SetSize(width or WINDOW.width, height or WINDOW.height)
		window:SetPoint('CENTER')
		window:SetFrameStrata('HIGH')
		window:SetToplevel(true)
		window:EnableMouse(true)
		window:SetTitle(title)
		window:Hide()
		ns:SetFrameMoveable(window)
		CreateFrame('Button', nil, window, 'UIPanelCloseButtonDefaultAnchors')
		table.insert(UISpecialFrames, window:GetName())

		local frame, canvas = createCanvas(SETTINGS)
		frame:SetParent(window)
		frame:SetPoint('TOPLEFT', WINDOW.insetX, -WINDOW.insetTop)
		frame:SetPoint('BOTTOMRIGHT', -WINDOW.insetX, WINDOW.insetBottom)
		frame:Show()

		if not _G[savedvariable] then
			_G[savedvariable] = {}
		end

		renderCanvasSettings(canvas, Settings.RegisterCanvasLayoutCategory(frame, title), savedvariable, settings, {cards = true, padLeft = WINDOW.padLeft, padRight = WINDOW.padRight})

		local header, left, right = frame.Header, CANVAS_SCROLL_INSET + WINDOW.padLeft, WINDOW.padRight - CANVAS_SCROLL_RIGHT
		header.Title:SetPoint('TOPLEFT', frame, 'TOPLEFT', left + WINDOW.titleInset, HEADER_TITLE_Y)
		header.DefaultsButton:ClearAllPoints()
		header.DefaultsButton:SetPoint('RIGHT', frame, 'TOPRIGHT', -right - WINDOW.titleInset, HEADER_TITLE_Y - header.Title:GetStringHeight() / 2)
		header.Divider:ClearAllPoints()
		header.Divider:SetPoint('TOPLEFT', frame, 'TOPLEFT', left, -HEADER_HEIGHT)
		header.Divider:SetPoint('TOPRIGHT', frame, 'TOPRIGHT', -right, -HEADER_HEIGHT)

		local stub = CreateFrame('Frame')
		stub:Hide()
		stub.Header = ns:CreateSettingsHeader(stub, title)
		local button = CreateFrame('Button', nil, stub, 'UIPanelButtonTemplate')
		button:SetPoint('TOPLEFT', CANVAS_PAD_LEFT, WINDOW.buttonY)
		button:SetSize(WINDOW.buttonWidth, WINDOW.buttonHeight)
		button:SetText(SETTINGS)
		button:SetScript('OnClick', function()
			SettingsPanel:Close(true)
			window:Show()
		end)

		local category = Settings.RegisterCanvasLayoutCategory(stub, title)
		Settings.RegisterAddOnCategory(category)
		settingsCategoryID = category:GetID()

		settingsHandler = settingsHandler or function()
			window:SetShown(not window:IsShown())
		end
	end)
end

--[[ namespace:RegisterSubSettings(_name_, _settings_) ![](https://img.shields.io/badge/function-blue)
Registers a set of `settings` as a sub-category. `name` must be unique.
Its values are stored in the main savedvariables, next to the root settings.

The `settings` are identical to that of `namespace:RegisterSettings`.
--]]
function ns:RegisterSubSettings(name, settings)
	ns:ArgCheck(name, 1, 'string')
	ns:ArgCheck(settings, 2, 'table')
	assert(not not self.settingsChildren, "can't register sub-settings without root settings")
	assert(not findSubSettings(self.settingsChildren, name), "can't register two sub-settings with the same name")
	table.insert(self.settingsChildren, {
		name = name,
		settings = visibleSettings(settings),
	})
end

--[[ namespace:RegisterSubSettingsCanvas(_name_, _callback_) ![](https://img.shields.io/badge/function-blue)
Registers a canvas sub-category. This does not handle savedvariables.

`name` must be unique, and `callback` is called with a canvas `frame` as payload.

Canvas frame has a custom method `SetDefaultsHandler` which takes a callback as arg1.
This callback is triggered when the "Defaults" button is clicked and the player confirms.
--]]
function ns:RegisterSubSettingsCanvas(name, callback)
	ns:ArgCheck(name, 1, 'string')
	ns:ArgCheck(callback, 2, 'function')
	assert(not not self.settingsChildren, "can't register sub-settings without root settings")
	assert(not findSubSettings(self.settingsChildren, name), "can't register two sub-settings with the same name")
	table.insert(self.settingsChildren, {
		name = name,
		callback = callback,
	})
end

--[[ namespace:SetSettingsHandler(_callback_) ![](https://img.shields.io/badge/function-blue)
Replaces what `namespace:OpenSettings()` does with `callback`, for addons with their own settings window.
--]]
function ns:SetSettingsHandler(callback)
	ns:ArgCheck(callback, 1, 'function')
	settingsHandler = callback
end

--[[ namespace:RegisterAddonCompartment() ![](https://img.shields.io/badge/function-blue)
Adds this addon to the minimap addon compartment. Clicking the entry calls `namespace:OpenSettings()`.
--]]
function ns:RegisterAddonCompartment()
	if AddonCompartmentFrame then
		AddonCompartmentFrame:RegisterAddon({
			text = C_AddOns.GetAddOnMetadata(ADDON_NAME, 'Title'),
			icon = C_AddOns.GetAddOnMetadata(ADDON_NAME, 'IconTexture')
				or C_AddOns.GetAddOnMetadata(ADDON_NAME, 'IconAtlas'),
			func = function()
				ns:OpenSettings()
			end,
		})
	end
end

--[[ namespace:OpenSettings() ![](https://img.shields.io/badge/function-blue)
Opens the settings panel for this addon, or calls the handler set with `namespace:SetSettingsHandler(callback)`.
--]]
function ns:OpenSettings()
	assert(not not settingsCategoryID, 'must register settings first')
	if settingsHandler then
		settingsHandler()
	elseif InCombatLockdown() then
		ns:Print(L.COMBAT_BLOCKED)
	else
		Settings.OpenToCategory(settingsCategoryID)
	end
end

--[[ namespace:RegisterSettingsSlash(_..._) ![](https://img.shields.io/badge/function-blue)
Wrapper for `namespace:RegisterSlash(...)`, except the callback is provided and will open the settings panel for this addon.
--]]
function ns:RegisterSettingsSlash(...)
	local data = {...}
	table.insert(data, function()
		ns:OpenSettings()
	end)

	ns:RegisterSlash(unpack(data))
end

--[[ namespace:GetOption(_key_) ![](https://img.shields.io/badge/function-blue)
Returns the value for the given option `key`.
--]]
function ns:GetOption(key)
	ns:ArgCheck(key, 1, 'string')
	assert(ns:AreOptionsLoaded(key), "options aren't loaded")
	local savedvariable = self.optionVariables[key]
	assert(_G[savedvariable][key] ~= nil, "key doesn't exist")
	return _G[savedvariable][key]
end

--[[ namespace:SetOption(_key_, _value_) ![](https://img.shields.io/badge/function-blue)
Sets a new `value` to the given options `key`.
--]]
function ns:SetOption(key, value)
	ns:ArgCheck(key, 1, 'string')
	assert(ns:AreOptionsLoaded(key), "options aren't loaded")
	local savedvariable = self.optionVariables[key]
	assert(_G[savedvariable][key] ~= nil, "key doesn't exist")

	local setting = settingsRegistry[key]
	if setting then
		setting:SetValue(value)
	else
		_G[savedvariable][key] = value
		ns:TriggerOptionCallback(key, value)
	end
end

--[[ namespace:AreOptionsLoaded([_key_]) ![](https://img.shields.io/badge/function-blue)
Checks to see if the savedvariables has been loaded in the game.
If `key` is given, checks specifically for the savedvariable backing that option key.
--]]
function ns:AreOptionsLoaded(key)
	if not self.optionVariables then
		return false
	end

	if key then
		local savedvariable = self.optionVariables[key]
		return not not (savedvariable and _G[savedvariable])
	end

	return next(self.optionVariables) ~= nil
end

--[[ namespace:RegisterOptionCallback(_key_, _callback_) ![](https://img.shields.io/badge/function-blue)
Register a `callback` function with the option `key`.
--]]
function ns:RegisterOptionCallback(key, callback)
	ns:ArgCheck(key, 1, 'string')
	ns:ArgCheck(callback, 2, 'function')

	if not self.settingsCallbacks then
		self.settingsCallbacks = {}
	end

	if not self.settingsCallbacks[key] then
		self.settingsCallbacks[key] = {}
	end

	table.insert(self.settingsCallbacks[key], callback)
end

--[[ namespace:TriggerOptionCallback(_key_, _value_) ![](https://img.shields.io/badge/function-blue)
Trigger all registered option callbacks for the given `key`, supplying the `value`.
--]]
function ns:TriggerOptionCallback(key, value)
	ns:ArgCheck(key, 1, 'string')

	if self.settingsCallbacks and self.settingsCallbacks[key] then
		for _, callback in next, self.settingsCallbacks[key] do
			local successful, ret = pcall(callback, value)
			if not successful then
				error(ret)
			end
		end
	end
end

do
	local function resetSlider(frame)
		frame.slider:UnregisterCallback('OnValueChanged', frame)
		frame.slider:Release()
	end

	local function createSlider(root, name, getter, setter, minValue, maxValue, steps, formatter)
		local element = root:CreateButton(name)
		local subMenu = element:CreateFrame()
		subMenu:AddResetter(resetSlider)
		subMenu:AddInitializer(function(frame)
			local slider = frame:AttachTemplate('MinimalSliderWithSteppersTemplate')
			slider:SetPoint('TOPLEFT', 0, -1)
			slider:SetSize(150, 25)
			slider:RegisterCallback('OnValueChanged', setter, frame)
			slider:Init(getter(), minValue, maxValue, (maxValue - minValue) / steps, {
				[SLIDER_VALUE_LABEL] = formatter or defaultSliderFormatter,
			})
			frame.slider = slider -- ref for resetter

			local pad = 30 -- for the label
			return slider:GetWidth() + pad, slider:GetHeight()
		end)

		return element
	end

	local function colorPickerClick(data)
		ColorPickerFrame:SetupColorPickerAndShow(data)
	end
	local function colorPickerChange(setting)
		local r, g, b = ColorPickerFrame:GetColorRGB()
		if #setting.default == 8 then
			local a = ColorPickerFrame:GetColorAlpha()
			ns:SetOption(setting.key, CreateColor(r, g, b, a):GenerateHexColor())
		else
			ns:SetOption(setting.key, CreateColor(r, g, b):GenerateHexColorNoAlpha())
		end
	end
	local function colorPickerReset(setting, previousColor)
		if #setting.default == 8 then
			ns:SetOption(setting.key, CreateColorFromHexString(previousColor):GenerateHexColor())
		else
			ns:SetOption(setting.key, CreateColorFromRGBHexString(previousColor):GenerateHexColorNoAlpha())
		end
	end

	local function menuGetter(setting, value)
		return ns:GetOption(setting.key) == value
	end
	local function menuSetter(setting, value)
		ns:SetOption(setting.key, value)
	end

	local function menuTooltip(button, element)
		GameTooltip:ClearAllPoints()
		GameTooltip:SetPoint('RIGHT', button, 'LEFT', -3, 0)
		GameTooltip:SetOwner(button, 'ANCHOR_PRESERVE')
		GameTooltip:ClearLines()
		GameTooltip:AddLine(element.text, 1, 1, 1)
		GameTooltip:AddLine(element.tooltip, nil, nil, nil, true)
		GameTooltip:Show()
	end

	local function registerMapSettings(savedvariable, settings)
		if not _G[savedvariable] then
			_G[savedvariable] = {}
		end

		ns.optionVariables = ns.optionVariables or {}
		for _, setting in next, settings do
			if _G[savedvariable][setting.key] == nil then
				_G[savedvariable][setting.key] = setting.default
			end
			ns.optionVariables[setting.key] = savedvariable
		end

		-- TODO: menus also has "new feature" flags/textures, see if we can hook into that

		local function isShown(setting)
			return not setting.requires or ns:GetOption(setting.requires)
		end

		Menu.ModifyMenu('MENU_WORLD_MAP_TRACKING', function(_, root)
			local shown = tFilter(settings, isShown, true)
			if #shown == 0 then
				return
			end

			root:CreateDivider()
			root:CreateTitle((ADDON_NAME:gsub('(%l)(%u)', '%1 %2')) .. HEADER_COLON)

			for _, setting in next, shown do
				local element
				if setting.type == 'toggle' then
					element = root:CreateCheckbox(setting.title, function()
						return ns:GetOption(setting.key)
					end, function()
						ns:SetOption(setting.key, not ns:GetOption(setting.key))
					end)
				elseif setting.type == 'slider' then
					element = createSlider(root, setting.title, function()
						return ns:GetOption(setting.key)
					end, function(_, value)
						ns:SetOption(setting.key, value)
					end, setting.minValue, setting.maxValue, setting.valueStep or 1, resolveSliderFormatter(setting.valueFormat))
				elseif setting.type == 'color' then
					local value = ns:GetOption(setting.key)
					local hasOpacity = #value == 8
					local color = hasOpacity and CreateColorFromHexString(value) or CreateColorFromRGBHexString(value)
					local r, g, b, a = color:GetRGBA()
					element = root:CreateColorSwatch(setting.title, colorPickerClick, {
						swatchFunc = GenerateClosure(colorPickerChange, setting),
						opacityFunc = GenerateClosure(colorPickerChange, setting),
						cancelFunc = GenerateClosure(colorPickerReset, setting),
						r = r,
						g = g,
						b = b,
						opacity = a,
						hasOpacity = hasOpacity,
					})
				elseif setting.type == 'menu' then
					element = root:CreateButton(setting.title)
					for _, option in next, setting.options do
						element:CreateRadio(
							option.label,
							GenerateClosure(menuGetter, setting),
							GenerateClosure(menuSetter, setting),
							option.value
						)
					end
				end

				if element and setting.tooltip then
					element.tooltip = setting.tooltip
					element:SetOnEnter(menuTooltip)
					element:SetOnLeave(GameTooltip_Hide)
				end
			end
		end)
	end

	--[[ namespace:RegisterMapSettings(_savedvariable_, _settings_) ![](https://img.shields.io/badge/function-blue)
	Registers a set of `settings` to inject into the world map tracking menu.
	The values will be stored by the `settings`' objects' `key` in `savedvariables`.

	The `settings` object is identical to the one for `namespace:RegisterSettings`. A setting with
	`requires` is left out of the menu while that option is off.
	--]]
	function ns:RegisterMapSettings(savedvariable, settings)
		ns:ArgCheck(savedvariable, 1, 'string')
		ns:ArgCheck(settings, 2, 'table')

		whenLoaded(function()
			registerMapSettings(savedvariable, settings)
		end)
	end
end

--[[ namespace:CreateToggle(_parent_, _label_, _getValue_, _setValue_) ![](https://img.shields.io/badge/function-blue)
Creates a native checkbox (Blizzard's own `SettingsCheckboxTemplate`, the same widget the settings
panel's own rows use) with an optional text label to its left, matching how the panel's own rows
read - pass an empty string for a row that carries its own label. `getValue`/`setValue` read/write
the checked state.

The template anchors its hover highlight to the checkbox's grandparent, which is the settings list's
own row. Here that is whatever frame the caller happens to nest the checkbox in, so the highlight is
re-anchored to the checkbox and its label.
--]]
local TOGGLE_HOVER_INSET = 4
local TOGGLE_LABEL_GAP = 2
function ns:CreateToggle(parent, label, getValue, setValue)
	ns:ArgCheck(label, 2, 'string')
	ns:ArgCheck(getValue, 3, 'function')
	ns:ArgCheck(setValue, 4, 'function')

	local checkbox = CreateFrame('CheckButton', nil, parent, 'SettingsCheckboxTemplate')
	checkbox:Init(getValue())
	checkbox:RegisterCallback('OnValueChanged', function(_, value)
		setValue(not not value)
	end, checkbox)

	if label ~= '' then
		checkbox.Text = checkbox:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
		checkbox.Text:SetPoint('RIGHT', checkbox, 'LEFT', -TOGGLE_LABEL_GAP, 0)
		checkbox.Text:SetText(label)
	end

	if checkbox.HoverBackground then
		checkbox.HoverBackground:ClearAllPoints()
		ns:SetPoint(checkbox.HoverBackground, 'TOPRIGHT', checkbox, 'TOPRIGHT', TOGGLE_HOVER_INSET, 0)

		if checkbox.Text then
			ns:SetPoint(checkbox.HoverBackground, 'BOTTOMLEFT', checkbox.Text, 'LEFT',
				-TOGGLE_HOVER_INSET, -checkbox:GetHeight() / 2)
		else
			ns:SetPoint(checkbox.HoverBackground, 'BOTTOMLEFT', checkbox, 'BOTTOMLEFT',
				-TOGGLE_HOVER_INSET, 0)
		end
	end

	return checkbox
end

--[[ namespace:CreateColorSwatch(_parent_, _getValue_, _setValue_[, _hasOpacity_][, _commitOnOkay_]) ![](https://img.shields.io/badge/function-blue)
Creates Blizzard's own `ColorSwatchTemplate`, sized to match `namespace:CreateToggle`. Clicking it
opens the color picker. `getValue` returns and `setValue` receives `r, g, b`, plus `a` with
`hasOpacity`, which also shows the picker's opacity slider; cancelling the picker hands back the
previous color. With `commitOnOkay`, `setValue` is only called once the picker closes with Okay;
picking colors only previews them on the swatch. Call `swatch:Refresh()` to redraw it after the value
changed elsewhere.

The swatch is sized in whole physical pixels with its rings inset from the outer square, so they stay
one pixel wide as long as the swatch itself starts on a whole pixel; see `namespace:SnapToPixelGrid`.
--]]
local SWATCH_WIDTH = 30
local SWATCH_HEIGHT = 29
local SWATCH_SIZE = 24

local function insetSwatchTexture(texture, anchor, inset)
	texture:ClearAllPoints()
	texture:SetPoint('TOPLEFT', anchor, 'TOPLEFT', inset, -inset)
	texture:SetPoint('BOTTOMRIGHT', anchor, 'BOTTOMRIGHT', -inset, inset)
end

local function sizeSwatch(swatch)
	local pixel = ns:PixelSize(swatch)
	local size = Round(SWATCH_SIZE / pixel) * pixel

	swatch.SwatchBg:SetSize(size, size)
	swatch.SwatchBg:ClearAllPoints()
	swatch.SwatchBg:SetPoint('BOTTOMLEFT', Round((SWATCH_WIDTH - SWATCH_SIZE) / 2 / pixel) * pixel, Round((SWATCH_HEIGHT - SWATCH_SIZE) / 2 / pixel) * pixel)
	insetSwatchTexture(swatch.InnerBorder, swatch.SwatchBg, pixel)
	insetSwatchTexture(swatch.Color, swatch.SwatchBg, 2 * pixel)
end

local pendingCommit, hooked

local function commitPendingColor()
	if pendingCommit then
		local commit = pendingCommit
		pendingCommit = nil
		commit()
	end
end

function ns:CreateColorSwatch(parent, getValue, setValue, hasOpacity, commitOnOkay)
	ns:ArgCheck(getValue, 2, 'function')
	ns:ArgCheck(setValue, 3, 'function')

	local swatch = CreateFrame('Button', nil, parent, 'ColorSwatchTemplate')
	swatch:SetSize(SWATCH_WIDTH, SWATCH_HEIGHT)
	swatch:SetScript('OnShow', sizeSwatch)
	sizeSwatch(swatch)

	function swatch:Refresh()
		local r, g, b, a = getValue()
		self:SetColorRGB(r, g, b)
		self.Color:SetAlpha(a or 1)
	end

	local info = {hasOpacity = hasOpacity}
	local pending

	info.swatchFunc = function()
		local r, g, b = ColorPickerFrame:GetColorRGB()
		local a = hasOpacity and ColorPickerFrame:GetColorAlpha() or nil

		if commitOnOkay then
			pending = {r, g, b, a}
			swatch:SetColorRGB(r, g, b)
			swatch.Color:SetAlpha(a or 1)
		else
			setValue(r, g, b, a)
			swatch:Refresh()
		end
	end

	info.opacityFunc = info.swatchFunc

	info.cancelFunc = function()
		if commitOnOkay then
			pending = nil
		else
			setValue(ColorPickerFrame:GetPreviousValues())
		end

		swatch:Refresh()
	end

	swatch:SetScript('OnClick', function()
		info.r, info.g, info.b, info.opacity = getValue()
		pending = nil

		if commitOnOkay then
			if not hooked then
				hooked = true
				ColorPickerFrame:HookScript('OnHide', commitPendingColor)
			end

			pendingCommit = function()
				if pending and ColorPickerFrame.swatchFunc == info.swatchFunc then
					setValue(unpack(pending))
					pending = nil
				end

				swatch:Refresh()
			end
		end

		ColorPickerFrame:SetupColorPickerAndShow(info)
	end)

	swatch:Refresh()

	return swatch
end

--[[ namespace:CreateSlider(_parent_, _minValue_, _maxValue_, _valueStep_, _getValue_, _setValue_) ![](https://img.shields.io/badge/function-blue)
Creates a native slider with +/- steppers (Blizzard's own `MinimalSliderWithSteppersTemplate`).
`getValue`/`setValue` read/write the numeric value.

The value is shown in an editable box where the template's read-only right-hand label would sit, so
it can be typed as well as dragged. Typed values are clamped to `minValue`/`maxValue`; anything that
is not a number is discarded and the box reverts.
--]]
local SLIDER_INPUT_WIDTH = 50
local SLIDER_INPUT_HEIGHT = 21
local SLIDER_INPUT_Y = 0.5
local SLIDER_INPUT_TEXT_TOP = 1
local SLIDER_INPUT_OFFSET = 25
local SLIDER_INPUT_INSET = 5

function ns:CreateSlider(parent, minValue, maxValue, valueStep, getValue, setValue)
	ns:ArgCheck(minValue, 2, 'number')
	ns:ArgCheck(maxValue, 3, 'number')
	ns:ArgCheck(valueStep, 4, 'number')
	ns:ArgCheck(getValue, 5, 'function')
	ns:ArgCheck(setValue, 6, 'function')

	local slider = CreateFrame('Frame', nil, parent, 'MinimalSliderWithSteppersTemplate')
	slider:Init(getValue(), minValue, maxValue, (maxValue - minValue) / valueStep)

	local input
	local current = getValue()

	local function Commit(text)
		local value = tonumber(text)

		if value then
			slider:SetValue(math.min(maxValue, math.max(minValue, value)))
		end

		input:Refresh()
	end

	input = ns:CreateEditBox(slider, function()
		return tostring(current)
	end, Commit)

	input:SetSize(SLIDER_INPUT_WIDTH, SLIDER_INPUT_HEIGHT)
	input:SetJustifyH('CENTER')
	input:SetTextInsets(0, SLIDER_INPUT_INSET, SLIDER_INPUT_TEXT_TOP, 0)
	input:SetPoint('LEFT', slider.Slider, 'RIGHT', SLIDER_INPUT_OFFSET, SLIDER_INPUT_Y)

	slider:RegisterCallback('OnValueChanged', function(_, value)
		current = value
		input:Refresh()
		setValue(value)
	end, slider)

	return slider
end

--[[ namespace:CreateAnchorPicker(_parent_, _getValue_, _setValue_, _minValue_, _maxValue_[, _points_]) ![](https://img.shields.io/badge/function-blue)
Creates an anchor control: a 3x3 grid of anchor points, each naming its point in a
tooltip, then X and Y steppers with a number field each, stacked beside the grid. `getValue` returns `point, x, y`; `setValue(point, x, y)` stores
them. X and Y are clamped to `minValue`..`maxValue`. `points`, if given, is an array of the anchor
points to offer; the other dots are hidden.

The picker carries `Refresh()`, for pushing an externally changed value back into it, and
`SetEnabled(enabled)`, which dims it and blocks input.

Usage:
```lua
local picker = namespace:CreateAnchorPicker(row, function()
	return db.point, db.x, db.y
end, function(point, x, y)
	db.point, db.x, db.y = point, x, y
end, -500, 500)
picker:SetPoint('TOPLEFT', 300, -6)
```
--]]
local ANCHOR_POINTS = {
	'TOPLEFT', 'TOP', 'TOPRIGHT',
	'LEFT', 'CENTER', 'RIGHT',
	'BOTTOMLEFT', 'BOTTOM', 'BOTTOMRIGHT',
}
local ANCHOR_GRID_SIZE = 64
local ANCHOR_GRID_MARGIN = 8
local ANCHOR_DOT_SIZE = 20
local ANCHOR_DOT_INSET = 12
local ANCHOR_DOT_STEP = 20
local ANCHOR_DOT_ALPHA = 0.55
local ANCHOR_DISABLED_ALPHA = 0.5
local ANCHOR_TEXT_GAP = 16
local ANCHOR_AXIS_WIDTH = 112
local ANCHOR_AXIS_OFFSET = 13
local ANCHOR_LABEL_WIDTH = 12
local ANCHOR_STEPPER_GAP = 4
local ANCHOR_INPUT_WIDTH = 44
local ANCHOR_PICKER_WIDTH = ANCHOR_GRID_SIZE + ANCHOR_TEXT_GAP + ANCHOR_AXIS_WIDTH

function ns:CreateAnchorPicker(parent, getValue, setValue, minValue, maxValue, points)
	ns:ArgCheck(getValue, 2, 'function')
	ns:ArgCheck(setValue, 3, 'function')
	ns:ArgCheck(minValue, 4, 'number')
	ns:ArgCheck(maxValue, 5, 'number')

	local picker = CreateFrame('Frame', nil, parent)
	picker:SetSize(ANCHOR_PICKER_WIDTH, ANCHOR_GRID_SIZE)

	local grid = picker:CreateTexture(nil, 'BORDER')
	grid:SetTexture(PANEL_ART_PATH .. 'options-frame-child')
	grid:SetTextureSliceMargins(ANCHOR_GRID_MARGIN, ANCHOR_GRID_MARGIN, ANCHOR_GRID_MARGIN, ANCHOR_GRID_MARGIN)
	grid:SetPoint('TOPLEFT')
	grid:SetSize(ANCHOR_GRID_SIZE, ANCHOR_GRID_SIZE)

	local function Commit(point, x, y)
		local currentPoint, currentX, currentY = getValue()

		x = math.min(maxValue, math.max(minValue, x or currentX))
		y = math.min(maxValue, math.max(minValue, y or currentY))
		setValue(point or currentPoint, x, y)
		picker:Refresh()
	end

	local function Step(button)
		local _, x, y = getValue()

		if button.axis == 1 then
			Commit(nil, x + button.delta)
		else
			Commit(nil, nil, y + button.delta)
		end
	end

	local dots = {}
	local controls = {}
	local dot

	for index, point in ipairs(ANCHOR_POINTS) do
		dot = CreateFrame('Button', nil, picker)
		dot:SetSize(ANCHOR_DOT_SIZE, ANCHOR_DOT_SIZE)
		dot:SetPoint('CENTER', grid, 'TOPLEFT', ANCHOR_DOT_INSET + ((index - 1) % 3) * ANCHOR_DOT_STEP,
			-ANCHOR_DOT_INSET - math.floor((index - 1) / 3) * ANCHOR_DOT_STEP)
		dot:SetHighlightTexture(PANEL_ART_PATH .. 'common-radiobutton-dot', 'ADD')
		dot:SetScript('OnClick', function()
			Commit(point)
		end)
		dot:SetScript('OnEnter', function(self)
			GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
			GameTooltip:SetText(self.point)
			GameTooltip:Show()
		end)
		dot:SetScript('OnLeave', GameTooltip_Hide)
		dot.point = point
		dot:SetShown(not points or tContains(points, point))
		dots[index] = dot
		controls[#controls + 1] = dot
	end

	local inputs = {}
	local label, back, forward, input

	for axis = 1, 2 do
		label = picker:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
		label:SetText(axis == 1 and 'X' or 'Y')

		input = ns:CreateEditBox(picker, function()
			return tostring((select(axis + 1, getValue())))
		end, function(text)
			local value = tonumber(text)

			if value then
				Commit(nil, axis == 1 and value or nil, axis == 2 and value or nil)
			else
				picker:Refresh()
			end
		end)
		input:SetSize(ANCHOR_INPUT_WIDTH, SLIDER_INPUT_HEIGHT)
		input:SetJustifyH('CENTER')
		input:SetTextInsets(0, SLIDER_INPUT_INSET, SLIDER_INPUT_TEXT_TOP, 0)

		back = CreateFrame('Button', nil, picker)
		back:SetSize(11, 19)
		back:SetNormalTexture(PANEL_ART_PATH .. 'minimal-sliderbar-button-left')
		back:GetNormalTexture():SetTexCoord(0, 11 / 16, 0, 19 / 32)
		back:SetPoint('LEFT', grid, 'RIGHT', ANCHOR_TEXT_GAP + ANCHOR_LABEL_WIDTH + ANCHOR_STEPPER_GAP, axis == 1 and ANCHOR_AXIS_OFFSET or -ANCHOR_AXIS_OFFSET)
		label:SetPoint('CENTER', back, 'LEFT', -ANCHOR_STEPPER_GAP - ANCHOR_LABEL_WIDTH / 2, 0)
		input:SetPoint('LEFT', back, 'RIGHT', ANCHOR_STEPPER_GAP + 4, 0)

		forward = CreateFrame('Button', nil, picker)
		forward:SetSize(9, 18)
		forward:SetNormalTexture(PANEL_ART_PATH .. 'minimal-sliderbar-button-right')
		forward:GetNormalTexture():SetTexCoord(0, 9 / 16, 0, 18 / 32)
		forward:SetPoint('LEFT', input, 'RIGHT', ANCHOR_STEPPER_GAP, 0)

		back.axis, back.delta = axis, -1
		back:SetScript('OnClick', Step)
		forward.axis, forward.delta = axis, 1
		forward:SetScript('OnClick', Step)

		inputs[axis] = input
		controls[#controls + 1] = input
		controls[#controls + 1] = back
		controls[#controls + 1] = forward
	end

	function picker:Refresh()
		local point = getValue()

		for _, button in ipairs(dots) do
			button:SetNormalTexture(PANEL_ART_PATH .. (button.point == point and 'common-radiobutton-dot' or 'common-dropdown-tickradial'))
			button:GetNormalTexture():SetAlpha(button.point == point and 1 or ANCHOR_DOT_ALPHA)
		end

		inputs[1]:Refresh()
		inputs[2]:Refresh()
	end

	function picker:SetEnabled(enabled)
		for _, control in ipairs(controls) do
			control:EnableMouse(enabled)
		end

		self:SetAlpha(enabled and 1 or ANCHOR_DISABLED_ALPHA)
	end

	picker:Refresh()

	return picker
end

--[[ namespace:CreateDropdown(_parent_, _options_, _getValue_, _setValue_[, _initializeItem_]) ![](https://img.shields.io/badge/function-blue)
Creates a native dropdown-with-steppers (Blizzard's own `SettingsDropdownWithButtonsTemplate`, the same
widget `Settings.CreateDropdown` rows use). `options` is an array of `{value = ..., label = ...}` tables.
`getValue`/`setValue` read/write the selected value.

`options` may instead be a function returning that array, which is called every time the menu opens,
for lists that can still grow after the dropdown is built.

`initializeItem`, if given, is called as `initializeItem(button, option)` for each list item, to customize its
appearance (e.g. font, an attached texture - see `namespace:CreateMediaDropdown`). It may optionally
return `width, height` to widen the row beyond its default text-driven size.
--]]
function ns:CreateDropdown(parent, options, getValue, setValue, initializeItem)
	assert(type(options) == 'table' or type(options) == 'function', 'arg2 must be a table or a function')
	ns:ArgCheck(getValue, 3, 'function')
	ns:ArgCheck(setValue, 4, 'function')

	local container = CreateFrame('Frame', nil, parent, 'SettingsDropdownWithButtonsTemplate')
	container.Dropdown:SetWidth(220)

	function container.Enable()
		container:SetEnabled(true)
	end

	function container.Disable()
		container:SetEnabled(false)
	end

	function container.GenerateMenu()
		container.Dropdown:GenerateMenu()
	end

	container.Dropdown:SetupMenu(function(_, rootDescription)
		for _, option in next, (type(options) == 'function' and options() or options) do
			local radio = rootDescription:CreateHighlightRadio(option.label, function()
				return getValue() == option.value
			end, function()
				setValue(option.value)
				container:GenerateMenu()
			end)

			if initializeItem then
				radio:AddInitializer(function(button)
					return initializeItem(button, option)
				end)
			end
		end
	end)
	container:GenerateMenu() -- populate initial selection text

	return container
end

--[[ namespace:CreateMediaDropdown(_parent_, _mediaType_, _getValue_, _setValue_) ![](https://img.shields.io/badge/function-blue)
Creates a `namespace:CreateDropdown` listing every [LibSharedMedia-3.0](https://www.curseforge.com/wow/addons/libsharedmedia-3-0)
item of `mediaType` ('font', 'statusbar', 'border' or 'sound'), with each option previewed - rendered in its own font,
showing its own texture, or played when picked.

`getValue`/`setValue` read/write the selected media name.

Usage:
```lua
local dropdown = ns:CreateMediaDropdown(parent, 'font', function()
	return ns.Config.textFontFace
end, function(name)
	ns.Config.textFontFace = name
end)
dropdown:SetPoint('TOPLEFT')
```
--]]
function ns:CreateMediaDropdown(parent, mediaType, getValue, setValue)
	ns:ArgCheck(mediaType, 2, 'string')
	ns:ArgCheck(getValue, 3, 'function')
	ns:ArgCheck(setValue, 4, 'function')
	assert(mediaType == 'font' or mediaType == 'statusbar' or mediaType == 'border' or mediaType == 'sound',
		"mediaType must be 'font', 'statusbar', 'border' or 'sound'")

	local LSM = LibStub('LibSharedMedia-3.0', true)
	assert(LSM, 'LibSharedMedia-3.0 is required for CreateMediaDropdown')

	local function GetOptions()
		local options = {}
		for _, name in next, LSM:List(mediaType) do
			table.insert(options, { value = name, label = name })
		end

		return options
	end

	local function OnSelect(name)
		setValue(name)

		if mediaType == 'sound' then
			local path = LSM:Fetch('sound', name)
			if path then
				PlaySoundFile(path, 'Master')
			end
		end
	end

	local function ApplyFontPreview(fontString, name)
		local path = name and LSM:Fetch('font', name)
		if not path then
			return
		end

		local _, size, flags = fontString:GetFont()
		local fontObjectName = 'HuddleMediaDropdownFont-' .. name
		local fontObject = _G[fontObjectName] or CreateFont(fontObjectName)
		fontObject:SetFont(path, size, flags)
		fontString:SetFontObject(fontObject)
	end

	local dropdown = ns:CreateDropdown(parent, GetOptions, getValue, OnSelect, function(button, option)
		if mediaType == 'font' then
			ApplyFontPreview(button.Text, option.value)
		elseif mediaType == 'statusbar' then
			local path = LSM:Fetch('statusbar', option.value)
			if not path then
				return
			end

			local textureWidth = 120
			local texture = button:AttachTexture()
			texture:SetPoint('RIGHT', -8, 0)
			texture:SetSize(textureWidth, 14)
			texture:SetTexture(path)

			button.Text:SetPoint('RIGHT', texture, 'LEFT', -6, 0)
			local width = button.Text:GetUnboundedStringWidth() + textureWidth + 40
			return width, button.Text:GetHeight()
		end
	end)

	LSM.RegisterCallback(dropdown, 'LibSharedMedia_Registered', function(_, registeredType)
		if registeredType == mediaType then
			dropdown:GenerateMenu()
		end
	end)

	if mediaType == 'font' then
		local function UpdateSelectedFontPreview()
			ApplyFontPreview(dropdown.Dropdown.Text, getValue())
		end
		dropdown.Dropdown:RegisterCallback('OnUpdate', UpdateSelectedFontPreview)
		UpdateSelectedFontPreview()
	end

	return dropdown
end

--[[ namespace:CreateSettingsHeader(_parent_, _title_) ![](https://img.shields.io/badge/function-blue)
Creates the content header the settings panel draws above a page - a `GameFontHighlightHuge` title,
a Defaults button at the top right, a Reload UI button left of it and an `Options_HorizontalDivider`
below it, at Blizzard's own size and offsets. Anchored to the top of `parent`.

The header carries `Title`, `DefaultsButton` and `ReloadButton`. Both buttons start hidden. The
settings panel shows the Reload UI button when a setting is marked `requiresReload`.

Usage:
```lua
local header = namespace:CreateSettingsHeader(frame, 'ManiaUF')
header.DefaultsButton:Show()
```
--]]

function ns:CreateSettingsHeader(parent, title)
	local header = CreateFrame('Frame', nil, parent)
	header:SetPoint('TOPLEFT')
	header:SetPoint('TOPRIGHT')
	ns:SetHeight(header, HEADER_HEIGHT)

	header.Title = header:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightHuge')
	header.Title:SetPoint('TOPLEFT', HEADER_TITLE_X, HEADER_TITLE_Y)
	header.Title:SetJustifyH('LEFT')
	header.Title:SetText(title)

	header.DefaultsButton = CreateFrame('Button', nil, header, 'UIPanelButtonTemplate')
	header.DefaultsButton:SetPoint('TOPRIGHT', HEADER_BUTTON_X, HEADER_BUTTON_Y)
	header.DefaultsButton:SetSize(HEADER_BUTTON_WIDTH, HEADER_BUTTON_HEIGHT)
	header.DefaultsButton:SetText(SETTINGS_DEFAULTS)
	header.DefaultsButton:Hide()

	header.ReloadButton = CreateFrame('Button', nil, header, 'UIPanelButtonTemplate')
	header.ReloadButton:SetPoint('RIGHT', header.DefaultsButton, 'LEFT', -HEADER_BUTTON_GAP, 0)
	header.ReloadButton:SetSize(HEADER_BUTTON_WIDTH, HEADER_BUTTON_HEIGHT)
	header.ReloadButton:SetText(RELOADUI)
	header.ReloadButton:SetScript('OnClick', ReloadUI)
	header.ReloadButton:Hide()

	header.Divider = header:CreateTexture(nil, 'ARTWORK')
	header.Divider:SetAtlas('Options_HorizontalDivider', TextureKitConstants.UseAtlasSize)
	header.Divider:SetPoint('TOP', 0, -HEADER_HEIGHT)

	return header
end

local PANEL_ART_FILE = PANEL_ART_PATH .. 'chatbubble-no-background.tga'
local PANEL_ART_FILE_VERTICAL = PANEL_ART_PATH .. 'chatbubblevertical-no-background.tga'

local function SetupPanelPieceVisuals(container, piece, setup, pieceLayout)
	if pieceLayout.file then
		piece:SetTexture(pieceLayout.file)
		piece:SetTexCoord(pieceLayout.left, pieceLayout.right, pieceLayout.top, pieceLayout.bottom)
		ns:SetSize(piece, pieceLayout.width, pieceLayout.height)
	elseif pieceLayout.atlas then
		piece:SetAtlas(pieceLayout.atlas)
	else
		piece:SetColorTexture(1, 1, 1, 1)
	end

	piece:SetHorizTile(false)
	piece:SetVertTile(false)
end

local PANEL_LAYOUT = {
	setupPieceVisualsFunction = SetupPanelPieceVisuals,
	TopLeftCorner = { file = PANEL_ART_FILE, width = 16, height = 16, left = 1 / 128, right = 33 / 128, top = 203 / 256, bottom = 235 / 256 },
	TopRightCorner = { file = PANEL_ART_FILE, width = 16, height = 16, left = 35 / 128, right = 67 / 128, top = 135 / 256, bottom = 167 / 256 },
	BottomLeftCorner = { file = PANEL_ART_FILE, width = 16, height = 15, left = 1 / 128, right = 33 / 128, top = 135 / 256, bottom = 165 / 256 },
	BottomRightCorner = { file = PANEL_ART_FILE, width = 16, height = 15, left = 1 / 128, right = 33 / 128, top = 169 / 256, bottom = 199 / 256 },
	TopEdge = { file = PANEL_ART_FILE, width = 16, height = 16, left = 0 / 128, right = 32 / 128, top = 35 / 256, bottom = 67 / 256 },
	BottomEdge = { file = PANEL_ART_FILE, width = 16, height = 15, left = 0 / 128, right = 32 / 128, top = 1 / 256, bottom = 31 / 256 },
	LeftEdge = { file = PANEL_ART_FILE_VERTICAL, width = 16, height = 16, left = 1 / 128, right = 33 / 128, top = 0, bottom = 1 },
	RightEdge = { file = PANEL_ART_FILE_VERTICAL, width = 16, height = 16, left = 35 / 128, right = 67 / 128, top = 0, bottom = 1 },
	Center = { layer = 'BACKGROUND', x = -12, y = 12, x1 = 12, y1 = -11 },
}

--[[ namespace:GetPanelLayout() ![](https://img.shields.io/badge/function-blue)
Returns the rounded chat bubble nine-slice layout the tab strip pills and insets use, for
`NineSliceUtil.ApplyLayout`. Its border pieces carry no fill, so the center color alone decides the
background, alpha included. Copy it to change a piece; a piece may name an `atlas` instead of a `file`, as the
center does when given one.
--]]
function ns:GetPanelLayout()
	return PANEL_LAYOUT
end

--[[ namespace:CreateSectionHeader(_parent_, _title_) ![](https://img.shields.io/badge/function-blue)
Creates a section header for use inside a settings page - a `GameFontHighlightLarge` caption with an
`Options_HorizontalDivider` along the bottom, one step down from the page title drawn by
`namespace:CreateSettingsHeader`. The caller anchors it.

The header carries `Title` and `Divider`. The caption is centred vertically, so controls belonging to
the section can be anchored to the header's `RIGHT` and line up with it.

Usage:
```lua
local section = namespace:CreateSectionHeader(page, 'Applies to')
section:SetPoint('TOPLEFT')
section:SetPoint('TOPRIGHT')
```
--]]
local SECTION_HEADER_HEIGHT = 32
local SECTION_TITLE_INSET = 12

function ns:CreateSectionHeader(parent, title)
	ns:ArgCheck(title, 2, 'string')

	local header = CreateFrame('Frame', nil, parent)
	ns:SetHeight(header, SECTION_HEADER_HEIGHT)

	header.Title = header:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightLarge')
	ns:SetPoint(header.Title, 'LEFT', header, 'LEFT', SECTION_TITLE_INSET, 0)
	header.Title:SetJustifyH('LEFT')
	header.Title:SetText(title)

	header.Divider = header:CreateTexture(nil, 'ARTWORK')
	header.Divider:SetAtlas('Options_HorizontalDivider')
	ns:SetPoint(header.Divider, 'BOTTOMLEFT', header, 'BOTTOMLEFT', 0, 0)
	ns:SetPoint(header.Divider, 'BOTTOMRIGHT', header, 'BOTTOMRIGHT', 0, 0)
	ns:SetPixelHeight(header.Divider)

	return header
end

--[[ namespace:CreateSectionCard(_parent_, _title_[, _onToggle_]) ![](https://img.shields.io/badge/function-blue)
Creates a collapsible card that groups the options of one section: a marble box in the tooltip
border whose top is a header strip, lit gold under the mouse, carrying `title` and a gold chevron. Clicking the header collapses or
expands it, then calls `onToggle(card, collapsed)` so the caller can lay out the page again.

The card carries `Header`, `Title` and `Body`. Put the section's rows into `Body`, then call
`SetBodyHeight(height)`; the card sizes itself. `SetCollapsed(collapsed)` and `IsCollapsed()` set and
read the state. `SetButtons(buttons)` lines up icon buttons parented to `Header` left of the arrow,
right to left, through `namespace:AlignButtons`.

Usage:
```lua
local card = namespace:CreateSectionCard(page, 'Bar', function()
	LayoutPage()
end)
card:SetPoint('TOPLEFT')
card:SetWidth(650)
card:SetButtons({ namespace:CreateIconButton(card.Header, namespace.ICON_COPY, ShowCopyMenu, 'Copy to') })
card:SetBodyHeight(170)
```
--]]
local SECTION_CARD = {
	background = 'Interface\\FrameGeneral\\UI-Background-Marble',
	headerHeight = 34,
	titleX = 14,
	arrowSize = 24,
	arrowX = -10,
	buttonGap = 6,
	bodyTop = 40,
	divider = { 1, 1, 1, 0.15 },
	bodyBottom = 6,
	fill = { 1, 1, 1, 0.035 },
	edge = { 0.55, 0.55, 0.55, 1 },
	litFill = { 1, 0.82, 0, 0.07 },
	litEdge = { 1, 0.82, 0, 1 },
	cardSlice = 7,
	cardOutset = 3,
}

local function TooltipBorder(parent, subLevel)
	local texture = parent:CreateTexture(nil, 'BORDER', nil, subLevel)
	texture:SetTexture(PANEL_ART_PATH .. 'tooltip-border')
	texture:SetTextureSliceMargins(SECTION_CARD.cardSlice, SECTION_CARD.cardSlice, SECTION_CARD.cardSlice, SECTION_CARD.cardSlice)
	ns:SetPoint(texture, 'TOPLEFT', parent, 'TOPLEFT', -SECTION_CARD.cardOutset, SECTION_CARD.cardOutset)
	ns:SetPoint(texture, 'BOTTOMRIGHT', parent, 'BOTTOMRIGHT', SECTION_CARD.cardOutset, -SECTION_CARD.cardOutset)

	return texture
end

function ns:CreateSectionCard(parent, title, onToggle)
	ns:ArgCheck(title, 2, 'string')

	local card = CreateFrame('Frame', nil, parent)
	card:SetFrameLevel(parent:GetFrameLevel())
	card.bodyHeight = 0

	card.Background = card:CreateTexture(nil, 'BACKGROUND', nil, -5)
	card.Background:SetTexture(SECTION_CARD.background, 'REPEAT', 'REPEAT')
	card.Background:SetHorizTile(true)
	card.Background:SetVertTile(true)
	card.Background:SetAllPoints()

	card.outset = SECTION_CARD.cardOutset
	card.Border = TooltipBorder(card, -5)

	card.Header = CreateFrame('Button', nil, card)
	card.Header:SetPoint('TOPLEFT')
	card.Header:SetPoint('TOPRIGHT')
	ns:SetHeight(card.Header, SECTION_CARD.headerHeight)

	card.HeaderFill = card:CreateTexture(nil, 'BACKGROUND')
	card.HeaderFill:SetAllPoints(card.Header)

	card.Divider = card:CreateTexture(nil, 'BACKGROUND', nil, 1)
	card.Divider:SetColorTexture(unpack(SECTION_CARD.divider))
	card.Divider:SetPoint('BOTTOMLEFT', card.Header)
	card.Divider:SetPoint('BOTTOMRIGHT', card.Header)
	ns:SetPixelHeight(card.Divider)

	card.Arrow = card.Header:CreateTexture(nil, 'OVERLAY')
	card.Arrow:SetTexture(PANEL_ART_PATH .. 'renown-arrow')
	card.Arrow:SetSize(SECTION_CARD.arrowSize, SECTION_CARD.arrowSize)
	card.Arrow:SetPoint('RIGHT', SECTION_CARD.arrowX, 0)

	card.Title = card.Header:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightLarge')
	card.Title:SetPoint('LEFT', SECTION_CARD.titleX, 0)
	card.Title:SetText(title)

	card.Body = CreateFrame('Frame', nil, card)
	ns:SetPoint(card.Body, 'TOPLEFT', card, 'TOPLEFT', 0, -SECTION_CARD.bodyTop)
	ns:SetPoint(card.Body, 'BOTTOMRIGHT', card, 'BOTTOMRIGHT', 0, SECTION_CARD.bodyBottom)

	function card:PaintHeader()
		self.HeaderFill:SetColorTexture(unpack(self.lit and SECTION_CARD.litFill or SECTION_CARD.fill))
		self.Border:SetVertexColor(unpack(self.lit and SECTION_CARD.litEdge or SECTION_CARD.edge))
		self.Divider:SetShown(not self.collapsed)
	end

	function card:UpdateHeight()
		self.Body:SetShown(not self.collapsed)
		ns:SetHeight(self, self.collapsed and SECTION_CARD.headerHeight or SECTION_CARD.bodyTop + self.bodyHeight + SECTION_CARD.bodyBottom)
	end

	function card:GetBodyTop()
		return SECTION_CARD.bodyTop
	end

	function card:SetBodyHeight(height)
		self.bodyHeight = height
		self:UpdateHeight()
	end

	function card:SetCollapsed(collapsed)
		self.collapsed = collapsed
		self.Arrow:SetRotation(collapsed and 0 or -math.pi / 2)
		self:PaintHeader()
		self:UpdateHeight()
	end

	function card:IsCollapsed()
		return not not self.collapsed
	end

	function card:SetButtons(buttons)
		ns:AlignButtons(buttons, 'RIGHT', SECTION_CARD.arrowX - SECTION_CARD.arrowSize - SECTION_CARD.buttonGap, 0)
	end

	card.Header:SetScript('OnClick', function()
		card:SetCollapsed(not card.collapsed)

		if onToggle then
			onToggle(card, card.collapsed)
		end
	end)
	card.Header:SetScript('OnEnter', function()
		card.lit = true
		card:PaintHeader()
	end)
	card.Header:SetScript('OnLeave', function()
		card.lit = false
		card:PaintHeader()
	end)

	card:SetCollapsed(false)

	return card
end

--[[ namespace:CreateInset(_parent_) ![](https://img.shields.io/badge/function-blue)
Creates a box for grouping controls inside a settings page, drawn with the same rounded nine-slice
border as the tab strip's pills so the two read as one family. The caller anchors and sizes it.

Mixes in `NineSlicePanelMixin`, so `SetBorderColor` and `SetCenterColor` retint it away from the
muted default. The frame level is left at the parent's, so rows anchored over it draw on top.

Usage:
```lua
local inset = namespace:CreateInset(page)
inset:SetPoint('TOPLEFT')
inset:SetPoint('BOTTOMRIGHT')
```
--]]
local INSET_BORDER = { 0.5, 0.5, 0.55, 0.8 }
local INSET_CENTER = { 0, 0, 0, 0.35 }

function ns:CreateInset(parent)
	local inset = CreateFrame('Frame', nil, parent)
	inset:SetFrameLevel(parent:GetFrameLevel())

	Mixin(inset, NineSlicePanelMixin)
	NineSliceUtil.ApplyLayout(inset, PANEL_LAYOUT)
	inset:SetBorderColor(INSET_BORDER[1], INSET_BORDER[2], INSET_BORDER[3], INSET_BORDER[4])
	inset:SetCenterColor(INSET_CENTER[1], INSET_CENTER[2], INSET_CENTER[3], INSET_CENTER[4])

	return inset
end

--[[ namespace:CreateChip(_parent_, _text_, _onClick_, _r_, _g_, _b_) ![](https://img.shields.io/badge/function-blue)
Creates a small clickable pill in the given color: a `namespace:CreateDot` and `text` inside a tinted
`namespace:CreateInset` border, sized to fit. Used to point at another page inside running text.
`onClick` is called with the chip when it is clicked. `chip:SetText(text)` changes the text and resizes it.

Usage:
```lua
local chip = namespace:CreateChip(banner, 'Shared', function()
	ShowSharedPage()
end, 0.4, 0.6, 1)
chip:SetPoint('LEFT', text, 'RIGHT', 6, 0)
```
--]]
local CHIP_HEIGHT = 22
local CHIP_DOT_X = 8
local CHIP_LABEL_X = 18
local CHIP_PADDING = 10
local CHIP_CENTER_SHADE = 0.2
local CHIP_TEXT_LIFT = 0.33
local CHIP_HIGHLIGHT_INSET = 3
local CHIP_HIGHLIGHT_ALPHA = 0.08

local function Lift(value)
	return value + (1 - value) * CHIP_TEXT_LIFT
end

function ns:CreateChip(parent, text, onClick, r, g, b)
	ns:ArgCheck(text, 2, 'string')
	ns:ArgCheck(onClick, 3, 'function')
	ns:ArgCheck(r, 4, 'number')

	local chip = CreateFrame('Button', nil, parent)
	Mixin(chip, NineSlicePanelMixin)
	NineSliceUtil.ApplyLayout(chip, PANEL_LAYOUT)
	chip:SetBorderColor(r, g, b, 1)
	chip:SetCenterColor(r * CHIP_CENTER_SHADE, g * CHIP_CENTER_SHADE, b * CHIP_CENTER_SHADE, 1)
	chip:SetScript('OnClick', onClick)

	local highlight = chip:CreateTexture(nil, 'HIGHLIGHT')
	highlight:SetColorTexture(1, 1, 1, CHIP_HIGHLIGHT_ALPHA)
	highlight:SetPoint('TOPLEFT', CHIP_HIGHLIGHT_INSET, -CHIP_HIGHLIGHT_INSET)
	highlight:SetPoint('BOTTOMRIGHT', -CHIP_HIGHLIGHT_INSET, CHIP_HIGHLIGHT_INSET)

	ns:CreateDot(chip, r, g, b):SetPoint('LEFT', CHIP_DOT_X, 0)

	chip.Label = chip:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
	chip.Label:SetPoint('LEFT', CHIP_LABEL_X, 0)
	chip.Label:SetTextColor(Lift(r), Lift(g), Lift(b))

	function chip:SetText(label)
		self.Label:SetText(label)
		self:SetSize(CHIP_LABEL_X + self.Label:GetStringWidth() + CHIP_PADDING, CHIP_HEIGHT)
	end

	chip:SetText(text)

	return chip
end

--[[ namespace:CreateIconTile(_parent_, _label_, _onClick_, _getValue_, _setValue_) ![](https://img.shields.io/badge/function-blue)
Creates a clickable tile with an icon, a label, an optional second line and a checkbox, drawn in a
`namespace:CreateInset` border. Used for a grid of things that can each be turned on and opened.
`onClick` is called with the tile when the tile itself is clicked. Without `getValue` and `setValue`
the tile has no checkbox. A tile whose checkbox is off draws greyed out.

`tile.Icon` is the icon texture. `tile:SetSubText(text)` sets the blue second line, `nil` hides it.
`tile:SetSelected(selected)` draws the tile gold. `tile:Refresh()` rereads `getValue`.

Usage:
```lua
local tile = namespace:CreateIconTile(grid, 'Combat', function()
	ShowCombatSettings()
end, function()
	return db.combat
end, function(value)
	db.combat = value
end)
tile.Icon:SetAtlas('UI-HUD-UnitFrame-Player-CombatIcon')
```
--]]
local TILE = {
	width = 150,
	height = 44,
	iconSize = 24,
	iconX = 8,
	labelX = 6,
	labelRight = 32,
	toggleX = -6,
	subGap = 1,
	subColor = { 0.4, 0.6, 1 },
	selectedBorder = { 1, 0.82, 0, 1 },
	selectedCenter = { 0.35, 0.26, 0, 0.6 },
	center = { 0, 0, 0, 0.6 },
	offAlpha = 0.5,
}

function ns:CreateIconTile(parent, label, onClick, getValue, setValue)
	ns:ArgCheck(label, 2, 'string')
	ns:ArgCheck(onClick, 3, 'function')

	local tile = CreateFrame('Button', nil, parent)
	Mixin(tile, NineSlicePanelMixin)
	NineSliceUtil.ApplyLayout(tile, PANEL_LAYOUT)
	tile:SetSize(TILE.width, TILE.height)
	tile:SetScript('OnClick', onClick)

	local highlight = tile:CreateTexture(nil, 'HIGHLIGHT')
	highlight:SetColorTexture(1, 1, 1, CHIP_HIGHLIGHT_ALPHA)
	highlight:SetPoint('TOPLEFT', CHIP_HIGHLIGHT_INSET, -CHIP_HIGHLIGHT_INSET)
	highlight:SetPoint('BOTTOMRIGHT', -CHIP_HIGHLIGHT_INSET, CHIP_HIGHLIGHT_INSET)

	tile.Icon = tile:CreateTexture(nil, 'ARTWORK')
	tile.Icon:SetSize(TILE.iconSize, TILE.iconSize)
	tile.Icon:SetPoint('LEFT', TILE.iconX, 0)

	tile.Label = tile:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
	tile.Label:SetPoint('LEFT', tile.Icon, 'RIGHT', TILE.labelX, 0)
	tile.Label:SetPoint('RIGHT', tile, 'RIGHT', -TILE.labelRight, 0)
	tile.Label:SetJustifyH('LEFT')
	tile.Label:SetWordWrap(false)
	tile.Label:SetText(label)

	tile.SubText = tile:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
	tile.SubText:SetPoint('TOPLEFT', tile.Label, 'BOTTOMLEFT', 0, -TILE.subGap)
	tile.SubText:SetTextColor(TILE.subColor[1], TILE.subColor[2], TILE.subColor[3])
	tile.SubText:Hide()

	if getValue then
		tile.Toggle = ns:CreateToggle(tile, '', getValue, function(value)
			setValue(value)
			tile:Refresh()
		end)
		tile.Toggle:SetPoint('RIGHT', TILE.toggleX, 0)
	end

	function tile:SetSubText(text)
		self.SubText:SetText(text)
		self.SubText:SetShown(text ~= nil)
		self.Label:ClearAllPoints()
		self.Label:SetPoint(text and 'BOTTOMLEFT' or 'LEFT', self.Icon, 'RIGHT', TILE.labelX, 0)
		self.Label:SetPoint('RIGHT', self, 'RIGHT', -TILE.labelRight, 0)
	end

	function tile:SetSelected(selected)
		self.selected = selected
		self:Refresh()
	end

	function tile:Refresh()
		local enabled = not getValue or getValue()

		if self.Toggle then
			self.Toggle:SetValue(enabled)
		end

		if self.selected then
			self:SetBorderColor(unpack(TILE.selectedBorder))
			self:SetCenterColor(unpack(TILE.selectedCenter))
		else
			self:SetBorderColor(unpack(INSET_BORDER))
			self:SetCenterColor(unpack(TILE.center))
		end

		self.Icon:SetDesaturated(not enabled)
		self.Icon:SetAlpha(enabled and 1 or TILE.offAlpha)
		self.Label:SetFontObject(enabled and 'GameFontHighlight' or 'GameFontDisable')
	end

	tile:Refresh()

	return tile
end

--[[ namespace:CreateIconSequence(_parent_, _onClick_) ![](https://img.shields.io/badge/function-blue)
Creates a row of numbered icon slots with arrows between them, for showing an ordered list of icons.
The first slot has a gold border. `onClick` is called as `onClick(slot, key)` when a slot is clicked.

`sequence:SetEntries(entries)` fills the row. Each entry is `{ key = ..., SetIcon = function(texture) }`;
`SetIcon` draws that entry's icon onto the slot's texture. The sequence resizes to fit its slots.

Usage:
```lua
local sequence = namespace:CreateIconSequence(row, function(slot, key)
	ShowSlotMenu(slot, key)
end)
sequence:SetEntries({ { key = 'combat', SetIcon = function(texture) texture:SetAtlas('UI-HUD-UnitFrame-Player-CombatIcon') end } })
```
--]]
local SEQUENCE = {
	slotSize = 28,
	iconInset = 4,
	arrowWidth = 9,
	arrowHeight = 18,
	arrowGap = 4,
	numberInset = 3,
	firstBorder = { 1, 0.82, 0, 1 },
	center = { 0, 0, 0, 0.6 },
}

function ns:CreateIconSequence(parent, onClick)
	ns:ArgCheck(onClick, 2, 'function')

	local sequence = CreateFrame('Frame', nil, parent)
	local slots, arrows = {}, {}

	sequence:SetSize(1, SEQUENCE.slotSize)

	local function GetSlot(index)
		local slot = slots[index]
		local arrow

		if slot then
			return slot, arrows[index]
		end

		slot = CreateFrame('Button', nil, sequence)
		Mixin(slot, NineSlicePanelMixin)
		NineSliceUtil.ApplyLayout(slot, PANEL_LAYOUT)
		slot:SetSize(SEQUENCE.slotSize, SEQUENCE.slotSize)
		slot:SetCenterColor(unpack(SEQUENCE.center))
		slot:SetScript('OnClick', function(self)
			onClick(self, self.key)
		end)

		local highlight = slot:CreateTexture(nil, 'HIGHLIGHT')
		highlight:SetColorTexture(1, 1, 1, CHIP_HIGHLIGHT_ALPHA)
		highlight:SetPoint('TOPLEFT', CHIP_HIGHLIGHT_INSET, -CHIP_HIGHLIGHT_INSET)
		highlight:SetPoint('BOTTOMRIGHT', -CHIP_HIGHLIGHT_INSET, CHIP_HIGHLIGHT_INSET)

		slot.Icon = slot:CreateTexture(nil, 'ARTWORK')
		slot.Icon:SetPoint('TOPLEFT', SEQUENCE.iconInset, -SEQUENCE.iconInset)
		slot.Icon:SetPoint('BOTTOMRIGHT', -SEQUENCE.iconInset, SEQUENCE.iconInset)

		slot.Number = slot:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall')
		slot.Number:SetPoint('BOTTOMRIGHT', -SEQUENCE.numberInset, SEQUENCE.numberInset)
		slot.Number:SetText(index)

		arrow = sequence:CreateTexture(nil, 'ARTWORK')
		arrow:SetTexture(PANEL_ART_PATH .. 'minimal-sliderbar-button-right')
		arrow:SetTexCoord(0, 9 / 16, 0, 18 / 32)
		arrow:SetSize(SEQUENCE.arrowWidth, SEQUENCE.arrowHeight)

		if index == 1 then
			slot:SetPoint('LEFT')
		else
			arrow:SetPoint('LEFT', slots[index - 1], 'RIGHT', SEQUENCE.arrowGap, 0)
			slot:SetPoint('LEFT', arrow, 'RIGHT', SEQUENCE.arrowGap, 0)
		end

		slots[index], arrows[index] = slot, arrow

		return slot, arrow
	end

	function sequence:SetEntries(entries)
		local slot, arrow

		for index, entry in ipairs(entries) do
			slot, arrow = GetSlot(index)
			slot.key = entry.key
			slot:SetBorderColor(unpack(index == 1 and SEQUENCE.firstBorder or INSET_BORDER))
			entry.SetIcon(slot.Icon)
			slot:Show()
			arrow:SetShown(index > 1)
		end

		for index = #entries + 1, #slots do
			slots[index]:Hide()
			arrows[index]:Hide()
		end

		self:SetWidth(math.max(1, #entries * SEQUENCE.slotSize + math.max(0, #entries - 1) * (SEQUENCE.arrowWidth + 2 * SEQUENCE.arrowGap)))
	end

	return sequence
end

--[[ namespace:ShowMenu(_owner_, _items_) ![](https://img.shields.io/badge/function-blue)
Opens a context menu at `owner` with one button per entry of `items`, an array of
`{text = ..., func = ...}`. `func` is called when its button is clicked.

Usage:
```lua
namespace:ShowMenu(button, {
	{ text = 'Reset Party', func = function() ResetUnit('party') end },
})
```
--]]
function ns:ShowMenu(owner, items)
	ns:ArgCheck(items, 2, 'table')

	MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
		for _, item in ipairs(items) do
			rootDescription:CreateButton(item.text, item.func)
		end
	end)
end

--[[ namespace:ShowChecklistPopup(_owner_, _title_, _subtitle_, _options_, _getButtonText_, _onConfirm_) ![](https://img.shields.io/badge/function-blue)
Opens a small popup below `owner` with `title`, a grey `subtitle`, `options` (an array of
`{value = ..., label = ...}`) as unchecked checkboxes and a button below them. Calling it again for
the same owner closes it; it also closes on a click outside it or when `owner` hides.

`getButtonText(count)` returns the button's text for the number of ticked boxes; the button is disabled
while none are ticked. Clicking it closes the popup and calls `onConfirm(values)` with the ticked
values, in list order.

Usage:
```lua
namespace:ShowChecklistPopup(button, 'Copy Bar to', 'Layout and own look settings', units, function(count)
	return string.format('Copy to %d units', count)
end, function(values)
	ns:CopySection(unit, values, section)
end)
```
--]]
do
	local POPUP_WIDTH = 220
	local POPUP_PADDING = 16
	local POPUP_GAP = 8
	local POPUP_LABEL_GAP = 8
	local POPUP_BUTTON_HEIGHT = 26
	local POPUP_CENTER = { 0, 0, 0, 0.95 }
	local POPUP_DIVIDER = { 0.5, 0.5, 0.55, 0.8 }

	local popup
	local rows = {}

	local function CheckedValues()
		local values = {}

		for _, row in ipairs(rows) do
			if row:IsShown() and row:GetChecked() then
				values[#values + 1] = row.value
			end
		end

		return values
	end

	local function UpdateButton()
		local count = #CheckedValues()

		popup.Button:SetText(popup.getButtonText(count))
		popup.Button:SetEnabled(count > 0)
	end

	local function CreatePopup()
		popup = ns:CreateInset(UIParent)
		popup:SetFrameStrata('DIALOG')
		popup:SetToplevel(true)
		popup:SetClampedToScreen(true)
		popup:EnableMouse(true)
		popup:SetWidth(POPUP_WIDTH)
		popup:SetCenterColor(POPUP_CENTER[1], POPUP_CENTER[2], POPUP_CENTER[3], POPUP_CENTER[4])
		popup:Hide()

		popup.Title = popup:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
		popup.Title:SetPoint('TOPLEFT', POPUP_PADDING, -POPUP_PADDING)

		popup.Subtitle = popup:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
		popup.Subtitle:SetPoint('TOPLEFT', popup.Title, 'BOTTOMLEFT', 0, -4)

		popup.Divider = popup:CreateTexture(nil, 'ARTWORK')
		popup.Divider:SetColorTexture(POPUP_DIVIDER[1], POPUP_DIVIDER[2], POPUP_DIVIDER[3], POPUP_DIVIDER[4])
		popup.Divider:SetHeight(1)

		popup.Button = ns:CreateButton(popup, '', function()
			local values = CheckedValues()
			popup:Hide()
			popup.onConfirm(values)
		end)
		popup.Button:SetHeight(POPUP_BUTTON_HEIGHT)
		popup.Button:SetPoint('TOPLEFT', popup.Divider, 'BOTTOMLEFT', 0, -POPUP_GAP)
		popup.Button:SetPoint('TOPRIGHT', popup.Divider, 'BOTTOMRIGHT', 0, -POPUP_GAP)

		popup:SetScript('OnShow', function(self)
			self:RegisterEvent('GLOBAL_MOUSE_DOWN')
		end)
		popup:SetScript('OnHide', function(self)
			self:UnregisterEvent('GLOBAL_MOUSE_DOWN')
			self.owner = nil
		end)
		popup:SetScript('OnEvent', function(self)
			if not self:IsMouseOver() and not self.owner:IsMouseOver() then
				self:Hide()
			end
		end)
	end

	local function GetRow(index)
		local row = rows[index]

		if not row then
			row = ns:CreateToggle(popup, '', function()
				return false
			end, UpdateButton)
			row.Label = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
			row.Label:SetPoint('LEFT', row, 'RIGHT', POPUP_LABEL_GAP, 0)
			rows[index] = row
		end

		return row
	end

	function ns:ShowChecklistPopup(owner, title, subtitle, options, getButtonText, onConfirm)
		ns:ArgCheck(title, 2, 'string')
		ns:ArgCheck(subtitle, 3, 'string')
		ns:ArgCheck(options, 4, 'table')
		ns:ArgCheck(getButtonText, 5, 'function')
		ns:ArgCheck(onConfirm, 6, 'function')

		if not popup then
			CreatePopup()
		end

		if popup:IsShown() and popup.owner == owner then
			popup:Hide()
			return
		end

		popup:Hide()
		popup.owner = owner
		popup.getButtonText = getButtonText
		popup.onConfirm = onConfirm
		popup.Title:SetText(title)
		popup.Subtitle:SetText(subtitle)

		local previous = popup.Subtitle
		local row

		for index, option in ipairs(options) do
			row = GetRow(index)
			row.value = option.value
			row.Label:SetText(option.label)
			row:SetChecked(false)
			row:ClearAllPoints()
			row:SetPoint('TOPLEFT', previous, 'BOTTOMLEFT', 0, index == 1 and -POPUP_GAP or 0)
			row:Show()
			previous = row
		end

		for index = #options + 1, #rows do
			rows[index]:Hide()
		end

		popup.Divider:ClearAllPoints()
		popup.Divider:SetPoint('TOPLEFT', previous, 'BOTTOMLEFT', 0, -POPUP_GAP)
		popup.Divider:SetPoint('RIGHT', popup, 'RIGHT', -POPUP_PADDING, 0)
		popup:SetHeight(2 * POPUP_PADDING + popup.Title:GetStringHeight() + 4 + popup.Subtitle:GetStringHeight()
			+ #options * GetRow(1):GetHeight() + 3 * POPUP_GAP + 1 + POPUP_BUTTON_HEIGHT)

		if not owner.checklistPopupHooked then
			owner.checklistPopupHooked = true
			owner:HookScript('OnHide', function(self)
				if popup.owner == self then
					popup:Hide()
				end
			end)
		end

		popup:ClearAllPoints()
		popup:SetPoint('TOPRIGHT', owner, 'BOTTOMRIGHT', 0, -2)
		UpdateButton()
		popup:Show()
	end
end

--[[ namespace:CreateCategoryButton(_parent_, _label_[, _onClick_]) ![](https://img.shields.io/badge/function-blue)
Creates a row for a vertical category list, drawn the way the settings panel draws its own category
list - the `Options_List_Active`/`Options_List_Hover` atlases behind a `GameFontHighlight`/`GameFontNormal`
label.

`onClick` is called with the button when it is clicked. The button carries `SetSelected(selected)`,
which the caller uses to clear the previously selected row, and `SetDot(r, g, b)`, which shows a
`namespace:CreateDot` at the right end of the row. `SetDot()` without a color hides it.

Usage:
```lua
local button = namespace:CreateCategoryButton(list, 'Player', function(self)
	ShowPage(self)
end)
button:SetPoint('TOPLEFT')
```
--]]
local CATEGORY_BUTTON_WIDTH = 175
local CATEGORY_BUTTON_HEIGHT = 20
local CATEGORY_LABEL_INSET = 12
local CATEGORY_ART_BLEED = 6

function ns:CreateCategoryButton(parent, label, onClick)
	ns:ArgCheck(label, 2, 'string')

	local button = CreateFrame('Button', nil, parent)
	ns:SetSize(button, CATEGORY_BUTTON_WIDTH, CATEGORY_BUTTON_HEIGHT)

	button.Texture = button:CreateTexture(nil, 'BACKGROUND')
	ns:SetPoint(button.Texture, 'LEFT', button, 'LEFT', -CATEGORY_ART_BLEED, 0)
	ns:SetPoint(button.Texture, 'RIGHT', button, 'RIGHT', CATEGORY_ART_BLEED, 0)
	ns:SetHeight(button.Texture, CATEGORY_BUTTON_HEIGHT)
	ns:DisableSharpening(button.Texture)

	button.Label = button:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
	ns:SetPoint(button.Label, 'LEFT', button, 'LEFT', CATEGORY_LABEL_INSET, 0)
	button.Label:SetJustifyH('LEFT')
	button.Label:SetText(label)

	function button:UpdateState()
		if self.selected then
			self.Label:SetFontObject('GameFontHighlight')
			self.Texture:SetAtlas('Options_List_Active')
			self.Texture:Show()
		elseif self.over then
			self.Label:SetFontObject('GameFontNormal')
			self.Texture:SetAtlas('Options_List_Hover')
			self.Texture:Show()
		else
			self.Label:SetFontObject('GameFontNormal')
			self.Texture:Hide()
		end
	end

	function button:SetSelected(selected)
		self.selected = selected
		self:UpdateState()
	end

	function button:SetDot(r, g, b)
		if not r then
			if self.Dot then
				self.Dot:Hide()
			end

			return
		end

		if not self.Dot then
			self.Dot = ns:CreateDot(self, r, g, b)
			self.Dot:SetPoint('RIGHT', -CATEGORY_LABEL_INSET, 0)
		end

		self.Dot:SetColorTexture(r, g, b)
		self.Dot:Show()
	end

	button:SetScript('OnEnter', function(self)
		self.over = true
		self:UpdateState()
	end)

	button:SetScript('OnLeave', function(self)
		self.over = false
		self:UpdateState()
	end)

	if onClick then
		button:SetScript('OnClick', onClick)
	end

	button:UpdateState()

	return button
end

--[[ namespace:CreateCategoryHeader(_parent_, _label_[, _onClick_]) ![](https://img.shields.io/badge/function-blue)
Creates a group header for a vertical category list, drawn the way the settings panel draws its own
category groups - a dark strip with a `GameFontHighlightMedium` label and faint lines that fade down
beside the rows under it. The header is 30 tall; place the group's first row 30 below its top.

`onClick` is called with the header when it is clicked. The label is exposed as `header.Label`.

Usage:
```lua
local header = namespace:CreateCategoryHeader(list, 'Bars', function(self)
	ToggleGroup(self)
end)
header:SetPoint('TOPLEFT')
```
--]]
do
	local CATEGORY_HEADER_HEIGHT = 30
	local CATEGORY_HEADER_ART_WIDTH = 199
	local CATEGORY_HEADER_ART_HEIGHT = 144
	local CATEGORY_HEADER_ART_SIZE = 256
	local CATEGORY_HEADER_LABEL_X, CATEGORY_HEADER_LABEL_Y = 20, -8

	function ns:CreateCategoryHeader(parent, label, onClick)
		ns:ArgCheck(label, 2, 'string')

		local header = CreateFrame('Button', nil, parent)
		ns:SetSize(header, CATEGORY_HEADER_ART_WIDTH, CATEGORY_HEADER_HEIGHT)

		header.Texture = header:CreateTexture(nil, 'BACKGROUND')
		header.Texture:SetTexture(PANEL_ART_PATH .. 'options-categoryheader')
		header.Texture:SetTexCoord(0, CATEGORY_HEADER_ART_WIDTH / CATEGORY_HEADER_ART_SIZE, 0, CATEGORY_HEADER_ART_HEIGHT / CATEGORY_HEADER_ART_SIZE)
		ns:SetSize(header.Texture, CATEGORY_HEADER_ART_WIDTH, CATEGORY_HEADER_ART_HEIGHT)
		ns:SetPoint(header.Texture, 'TOPLEFT', header, 'TOPLEFT', 0, 0)

		header.Label = header:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightMedium')
		ns:SetPoint(header.Label, 'TOPLEFT', header, 'TOPLEFT', CATEGORY_HEADER_LABEL_X, CATEGORY_HEADER_LABEL_Y)
		header.Label:SetJustifyH('LEFT')
		header.Label:SetText(label)

		if onClick then
			header:SetScript('OnClick', onClick)
		end

		return header
	end
end

--[[ namespace:CreateEditBox(_parent_, _getValue_, _setValue_[, _showSaveButton_]) ![](https://img.shields.io/badge/function-blue)
Creates a single-line text field (Blizzard's own `InputBoxTemplate`). `getValue`/`setValue` read/write
the string; `setValue` runs on enter, and escape restores the stored value. The box carries
`Refresh()`, for pushing an externally changed value back into it.

With `showSaveButton`, a Save button appears to the right of the box while its text differs from the
stored value, and clicking it does the same as enter. It is exposed as `editBox.SaveButton`.

Usage:
```lua
local editBox = namespace:CreateEditBox(parent, function()
	return ns.Config.format
end, function(text)
	ns.Config.format = text
end)
editBox:SetPoint('TOPLEFT')
```
--]]
local EDITBOX_WIDTH = 250
local EDITBOX_HEIGHT = 20
local EDITBOX_BUTTON_GAP = 6
local EDITBOX_BUTTON_PADDING = 24

function ns:CreateEditBox(parent, getValue, setValue, showSaveButton)
	ns:ArgCheck(getValue, 2, 'function')
	ns:ArgCheck(setValue, 3, 'function')

	local editBox = CreateFrame('EditBox', nil, parent, 'InputBoxTemplate')
	editBox:SetSize(EDITBOX_WIDTH, EDITBOX_HEIGHT)
	editBox:SetAutoFocus(false)
	editBox:SetFontObject('ChatFontNormal')
	editBox:SetText(getValue() or '')

	local function UpdateSaveButton()
		if editBox.SaveButton then
			editBox.SaveButton:SetShown(editBox:GetText() ~= (getValue() or ''))
		end
	end

	local function Save()
		setValue(editBox:GetText())
		editBox:ClearFocus()
		UpdateSaveButton()
	end

	function editBox:Refresh()
		self:SetText(getValue() or '')
		self:SetCursorPosition(0)
		UpdateSaveButton()
	end

	function editBox:SetEnabled(enabled)
		GetEditBoxMetatable().__index.SetEnabled(self, enabled)
		self:SetTextColor((enabled and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR):GetRGB())
	end

	function editBox:Enable()
		self:SetEnabled(true)
	end

	function editBox:Disable()
		self:SetEnabled(false)
	end

	editBox:SetScript('OnEnterPressed', Save)

	editBox:SetScript('OnEscapePressed', function(self)
		self:Refresh()
		self:ClearFocus()
	end)

	if showSaveButton then
		local button = CreateFrame('Button', nil, editBox, 'UIPanelButtonTemplate')
		button:SetText(SAVE)
		button:SetSize(button:GetTextWidth() + EDITBOX_BUTTON_PADDING, EDITBOX_HEIGHT + 2)
		button:SetPoint('LEFT', editBox, 'RIGHT', EDITBOX_BUTTON_GAP, 0)
		button:SetScript('OnClick', Save)
		button:Hide()
		editBox.SaveButton = button

		editBox:SetScript('OnTextChanged', UpdateSaveButton)
	end

	editBox:SetCursorPosition(0)

	return editBox
end

--[[ namespace:CreateTabSystem(_parent_, _labels_, _onSelect_[, _spacing_]) ![](https://img.shields.io/badge/function-blue)
Creates a horizontal row of tabs using Blizzard's own `TabSystemTemplate` with
`TabSystemTopButtonTemplate` tabs, the raised folder tabs that sit on top of a panel. `labels` is an
array of strings, one per tab. `onSelect` is called with the tab's index whenever a tab is chosen.

The returned frame carries `SelectTab(index)` for selecting one from code, which also fires `onSelect`.

Usage:
```lua
local tabs = namespace:CreateTabSystem(frame, {'General', 'Player'}, function(index)
	ShowPage(index)
end)
tabs:SetPoint('BOTTOMLEFT', panel, 'TOPLEFT', 16, -3)
tabs:SelectTab(1)
```
--]]
local TAB_TEMPLATE = 'TabSystemTopButtonTemplate'
local TAB_SPACING = 1
local TAB_ACTIVE_RISE = 6

function ns:CreateTabSystem(parent, labels, onSelect, spacing)
	assert(type(labels) == 'table', 'arg2 must be a table')
	ns:ArgCheck(onSelect, 3, 'function')

	local tabs = CreateFrame('Frame', nil, parent, 'TabSystemTemplate')
	tabs.tabTemplate = TAB_TEMPLATE
	tabs.tabPool = CreateFramePool('BUTTON', tabs, TAB_TEMPLATE, nil, nil, function(tab)
		tab.selectedFontObject = GameFontHighlight
		tab.unselectedFontObject = GameFontNormal
		tab.textPadding = 20
		tab:SetNormalFontObject(GameFontNormal)
		tab:SetHighlightFontObject(GameFontHighlight)

		local SetTabHeight = tab.SetTabHeight

		function tab:SetTabHeight(height)
			SetTabHeight(self, height)
			self.LeftActive:SetHeight(height + TAB_ACTIVE_RISE)
			self.MiddleActive:SetHeight(height + TAB_ACTIVE_RISE)
			self.RightActive:SetHeight(height + TAB_ACTIVE_RISE)
		end
	end)
	tabs.spacing = spacing or TAB_SPACING
	tabs:SetTabSelectedCallback(function(index)
		onSelect(index)
	end)

	for _, label in ipairs(labels) do
		tabs:AddTab(label)
	end

	tabs:Layout()

	function tabs:SelectTab(index)
		self:SetTab(index)
	end

	return tabs
end

--[[ namespace:CreateEditableTabStrip(_parent_, _width_, _onSelect_, _onCreate_, _onRename_, _onDelete_) ![](https://img.shields.io/badge/function-blue)
Creates a wrapping row of pills the user can create, rename and delete. Call
`strip:SetEntries(entries, selectedKey)` any time the underlying list changes; the strip fully
re-renders from what it is given rather than tracking its own state.

Each entry is `{ key, label, locked }`. A locked entry shows a lock icon and has no delete control.
Unlocked entries can be renamed by double-clicking the label and deleted via an (x) control. A
trailing "+ New" pill is always drawn for creating entries.

`onSelect(key)`, `onCreate(label)`, `onRename(key, label)` and `onDelete(key)` fire on the
corresponding user action. Create/rename only fire on a non-empty confirm.

Usage:
```lua
local strip = namespace:CreateEditableTabStrip(frame, 400, function(key)
	ShowElement(key)
end, function(label)
	CreateElement(label)
end, function(key, label)
	RenameElement(key, label)
end, function(key)
	ConfirmDelete(key)
end)
strip:SetPoint('TOPLEFT')
strip:SetEntries(GetEntries(), selectedKey)
```
--]]
local TAB_STRIP_HEIGHT = 32
local TAB_STRIP_ROW_GAP = 6
local TAB_STRIP_SPACING = 6
local TAB_STRIP_TEXT_PADDING = 28
local TAB_STRIP_ICON_SIZE = 14
local TAB_STRIP_DELETE_SIZE = 16
local TAB_STRIP_DELETE_GAP = 6
local TAB_STRIP_DELETE_PADDING = TAB_STRIP_DELETE_SIZE + TAB_STRIP_DELETE_GAP
local TAB_STRIP_DELETE_ALPHA = 0.7
local TAB_STRIP_DELETE_COLOR = { 0.9, 0.32, 0.32 }
local TAB_STRIP_EDITBOX_WIDTH = 160
local TAB_STRIP_EDITBOX_HEIGHT = 20
local TAB_STRIP_EDITBOX_INSET = 8
local TAB_STRIP_EDITBOX_OVERHANG = 5
local TAB_STRIP_EDITBOX_PILL = TAB_STRIP_EDITBOX_WIDTH + 2 * TAB_STRIP_EDITBOX_INSET + TAB_STRIP_EDITBOX_OVERHANG
local TAB_STRIP_LOCK_MARKUP = CreateAtlasMarkup('activities-icon-lock', 17, 22) .. ' '
local TAB_STRIP_NEW_LABEL = CreateAtlasMarkup('uitools-icon-plus', TAB_STRIP_ICON_SIZE, TAB_STRIP_ICON_SIZE, 0, 0, 115, 191, 115) .. ' New'
local TAB_STRIP_CENTER_SHADE = 179 / 255
local TAB_STRIP_CREATE = 'create'

local function ShadeCenter(color)
	local alpha = color[4] or 1
	local shaded = 1 - (1 - alpha) * (1 - TAB_STRIP_CENTER_SHADE)
	local scale = alpha * (1 - TAB_STRIP_CENTER_SHADE) / shaded

	return { color[1] * scale, color[2] * scale, color[3] * scale, shaded }
end

local TAB_STRIP_COLOR_NORMAL = { border = { 0.6, 0.6, 0.65, 0.9 }, center = ShadeCenter({ 0.18, 0.18, 0.2, 0.85 }) }
local TAB_STRIP_COLOR_HOVER = { border = { 0.85, 0.85, 0.9, 1 }, center = ShadeCenter({ 0.28, 0.28, 0.32, 0.9 }) }
local TAB_STRIP_COLOR_SELECTED = { border = { 0.36, 0.52, 0.88, 1 }, center = ShadeCenter({ 0.24, 0.36, 0.62, 1 }) }
local TAB_STRIP_COLOR_NEW = { border = { 0.45, 0.75, 0.45, 0.9 }, center = ShadeCenter({ 0.16, 0.22, 0.16, 0.85 }) }
local TAB_STRIP_COLOR_NEW_HOVER = { border = { 0.55, 0.85, 0.55, 1 }, center = ShadeCenter({ 0.24, 0.32, 0.24, 0.9 }) }

local function TintPill(pill, color)
	pill:SetBorderColor(color.border[1], color.border[2], color.border[3], color.border[4] or 1)
	pill:SetCenterColor(color.center[1], color.center[2], color.center[3], color.center[4] or 1)
end

local function UpdatePillColor(pill)
	local color = TAB_STRIP_COLOR_NORMAL

	if pill.isNew then
		color = pill.over and TAB_STRIP_COLOR_NEW_HOVER or TAB_STRIP_COLOR_NEW
	elseif pill.selected then
		color = TAB_STRIP_COLOR_SELECTED
	elseif pill.over then
		color = TAB_STRIP_COLOR_HOVER
	end

	TintPill(pill, color)
end

local function SetPillText(pill, text, reserved, isEditing)
	pill.Text:SetText(text)

	local width = pill.Text:GetStringWidth() + TAB_STRIP_TEXT_PADDING + reserved

	if isEditing then
		width = math.max(width, TAB_STRIP_EDITBOX_PILL)
	end

	return 2 * math.ceil(width / 2)
end

local function CreateTabStripDeleteButton(pill, onDelete)
	local button = CreateFrame('Button', nil, pill)
	ns:SetSize(button, TAB_STRIP_DELETE_SIZE, TAB_STRIP_DELETE_SIZE)
	ns:SetPoint(button, 'RIGHT', pill, 'RIGHT', -TAB_STRIP_DELETE_GAP, 0)

	local color = TAB_STRIP_DELETE_COLOR
	local icon = button:CreateTexture(nil, 'OVERLAY')
	icon:SetAtlas('uitools-icon-close')
	ns:SetSize(icon, TAB_STRIP_ICON_SIZE, TAB_STRIP_ICON_SIZE)
	ns:SetPoint(icon, 'CENTER', button, 'CENTER', 0, 0)
	icon:SetVertexColor(color[1], color[2], color[3], TAB_STRIP_DELETE_ALPHA)
	button.Icon = icon

	button:SetScript('OnEnter', function()
		icon:SetVertexColor(color[1], color[2], color[3], 1)
	end)

	button:SetScript('OnLeave', function()
		icon:SetVertexColor(color[1], color[2], color[3], TAB_STRIP_DELETE_ALPHA)
	end)

	button:SetScript('OnClick', function()
		onDelete(pill.key)
	end)

	return button
end

function ns:CreateEditableTabStrip(parent, width, onSelect, onCreate, onRename, onDelete)
	ns:ArgCheck(width, 2, 'number')
	ns:ArgCheck(onSelect, 3, 'function')
	ns:ArgCheck(onCreate, 4, 'function')
	ns:ArgCheck(onRename, 5, 'function')
	ns:ArgCheck(onDelete, 6, 'function')

	local container = CreateFrame('Frame', nil, parent)
	container:SetWidth(width)

	local pillPool = {}
	local entries = {}
	local selectedKey
	local editing
	local Layout, StopEditing

	local editBox = CreateFrame('EditBox', nil, container, 'InputBoxTemplate')
	ns:SetHeight(editBox, TAB_STRIP_EDITBOX_HEIGHT)
	editBox:SetAutoFocus(true)
	editBox:SetFontObject('ChatFontNormal')
	editBox:Hide()

	function StopEditing()
		if not editing then
			return
		end

		editing = nil
		editBox:Hide()
		Layout()
	end

	local function CommitEdit()
		local text = editBox:GetText()
		local target = editing

		StopEditing()

		if text == '' then
			return
		end

		if target == TAB_STRIP_CREATE then
			onCreate(text)
		else
			onRename(target, text)
		end
	end

	editBox:SetScript('OnEnterPressed', CommitEdit)
	editBox:SetScript('OnEscapePressed', StopEditing)
	editBox:SetScript('OnEditFocusLost', StopEditing)

	local function StartEditing(target, pill, currentText)
		editBox:ClearAllPoints()
		ns:SetPoint(editBox, 'LEFT', pill, 'LEFT', TAB_STRIP_EDITBOX_INSET + TAB_STRIP_EDITBOX_OVERHANG, 0)
		editBox:SetWidth(pill:GetWidth() - 2 * TAB_STRIP_EDITBOX_INSET - TAB_STRIP_EDITBOX_OVERHANG)
		editBox:SetText(currentText or '')
		editBox:Show()
		editBox:SetFocus()
		editBox:HighlightText()
	end

	local function GetPill(index)
		local pill = pillPool[index]

		if pill then
			return pill
		end

		pill = CreateFrame('Button', nil, container)
		Mixin(pill, NineSlicePanelMixin)
		NineSliceUtil.ApplyLayout(pill, PANEL_LAYOUT)

		pill.Text = pill:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
		ns:SetPoint(pill.Text, 'CENTER', pill, 'CENTER', 0, 0)

		pill:SetScript('OnClick', function()
			if pill.key then
				onSelect(pill.key)
			elseif editing ~= TAB_STRIP_CREATE then
				editing = TAB_STRIP_CREATE
				Layout()
			end
		end)

		pill:SetScript('OnDoubleClick', function()
			if pill.key and not pill.locked and editing ~= pill.key then
				editing = pill.key
				Layout()
			end
		end)

		pill:SetScript('OnEnter', function()
			pill.over = true
			UpdatePillColor(pill)
		end)

		pill:SetScript('OnLeave', function()
			pill.over = false
			UpdatePillColor(pill)
		end)

		pillPool[index] = pill

		return pill
	end

	local function PlacePill(pill, x, row, entryWidth)
		if x > 0 and x + entryWidth > width then
			x, row = 0, row + 1
		end

		ns:SetSize(pill, entryWidth, TAB_STRIP_HEIGHT)
		pill:ClearAllPoints()
		ns:SetPoint(pill, 'TOPLEFT', container, 'TOPLEFT', x, -row * (TAB_STRIP_HEIGHT + TAB_STRIP_ROW_GAP))
		pill:Show()

		return x + entryWidth + TAB_STRIP_SPACING, row
	end

	function Layout()
		local x, row = 0, 0
		local index = 0
		local pill, pillWidth, isEditing

		for _, entry in ipairs(entries) do
			index = index + 1
			pill = GetPill(index)
			pill.key = entry.key
			pill.locked = entry.locked
			pill.isNew = false
			pill.selected = entry.key == selectedKey
			isEditing = editing == entry.key

			pillWidth = SetPillText(pill, (entry.locked and TAB_STRIP_LOCK_MARKUP or '') .. entry.label,
				entry.locked and 0 or TAB_STRIP_DELETE_PADDING, isEditing)

			x, row = PlacePill(pill, x, row, pillWidth)
			UpdatePillColor(pill)

			if entry.locked then
				if pill.DeleteButton then
					pill.DeleteButton:Hide()
				end
			else
				pill.DeleteButton = pill.DeleteButton or CreateTabStripDeleteButton(pill, onDelete)
				pill.DeleteButton:SetShown(not isEditing)
			end

			pill.Text:SetShown(not isEditing)

			if isEditing then
				StartEditing(entry.key, pill, entry.label)
			end
		end

		index = index + 1
		pill = GetPill(index)
		pill.key = nil
		pill.locked = nil
		pill.isNew = true
		pill.selected = false
		isEditing = editing == TAB_STRIP_CREATE

		if pill.DeleteButton then
			pill.DeleteButton:Hide()
		end

		pillWidth = SetPillText(pill, TAB_STRIP_NEW_LABEL, 0, isEditing)
		x, row = PlacePill(pill, x, row, pillWidth)
		UpdatePillColor(pill)

		pill.Text:SetShown(not isEditing)

		if isEditing then
			StartEditing(TAB_STRIP_CREATE, pill)
		end

		for position = index + 1, #pillPool do
			pillPool[position]:Hide()
		end

		container:SetHeight((row + 1) * TAB_STRIP_HEIGHT + row * TAB_STRIP_ROW_GAP)
	end

	function container:SetEntries(newEntries, newSelectedKey)
		entries = newEntries
		selectedKey = newSelectedKey
		Layout()
	end

	return container
end

--[[ namespace:CreateDescription(_parent_, _width_, _text_) ![](https://img.shields.io/badge/function-blue)
Creates a block of wrapping explanatory text for the top of a settings page, sized to `width` and
setting its own height to fit however many lines that takes. Call `description:SetText(text)` to
change it; the height is recomputed.

Usage:
```lua
local description = namespace:CreateDescription(page, 640, 'Only one of these is shown at a time.')
description:SetPoint('TOPLEFT')
```
--]]
local DESCRIPTION_SPACING = 2

function ns:CreateDescription(parent, width, text)
	ns:ArgCheck(width, 2, 'number')
	ns:ArgCheck(text, 3, 'string')

	local container = CreateFrame('Frame', nil, parent)
	container:SetWidth(width)

	local fontString = container:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
	ns:SetPoint(fontString, 'TOPLEFT', container, 'TOPLEFT', 0, 0)
	ns:SetWidth(fontString, width)
	fontString:SetJustifyH('LEFT')
	fontString:SetJustifyV('TOP')
	fontString:SetSpacing(DESCRIPTION_SPACING)
	fontString:SetTextColor(GRAY_FONT_COLOR:GetRGB())
	container.Text = fontString

	function container:SetText(value)
		fontString:SetText(value)
		container:SetHeight(fontString:GetStringHeight())
	end

	container:SetText(text)

	return container
end

--[[ namespace:CreateOrderedList(_parent_, _width_, _onMove_, _onRemove_) ![](https://img.shields.io/badge/function-blue)
Creates a vertical list of rows the user can reorder and remove. Call `list:SetEntries(entries)` any
time the underlying list changes; the list fully re-renders from what it is given rather than
tracking its own state.

Each entry is `{ key, label }`. List order is row order, top first. Every row carries up, down and
(x) controls; up is disabled on the first row and down on the last.

`onMove(key, delta)` fires with `-1` for up and `1` for down, and `onRemove(key)` fires on the (x)
control. Pass `nil` for `onMove` to drop the up and down controls, for a list that only removes. Neither callback is given the new list - the widget never owns the data, so change it and
call `SetEntries` again.

`list:SetEnabled(enabled)` greys the labels and disables every row control, for lists whose contents
are read-only in the current context. The setting persists across `SetEntries`.

Each row's controls sit at its left edge, in up/down/remove order, with the left-justified label
following them.

Usage:
```lua
local list = namespace:CreateOrderedList(frame, 300, function(key, delta)
	MoveMember(key, delta)
	list:SetEntries(GetMembers())
end, function(key)
	RemoveMember(key)
	list:SetEntries(GetMembers())
end)
list:SetPoint('TOPLEFT')
list:SetEntries(GetMembers())
```
--]]
local ORDERED_LIST_ROW_HEIGHT = 24
local ORDERED_LIST_ROW_GAP = 2
local ORDERED_LIST_BUTTON_SIZE = 20
local ORDERED_LIST_BUTTON_GAP = 4
local ORDERED_LIST_LABEL_GAP = 8
local ORDERED_LIST_MIN_HEIGHT = 1

local function CreateOrderedListButton(row, icon, onClick)
	local button = CreateFrame('Button', nil, row, 'UIPanelSquareButton')
	ns:SetSize(button, ORDERED_LIST_BUTTON_SIZE, ORDERED_LIST_BUTTON_SIZE)
	SquareButton_SetIcon(button, icon)

	button:SetScript('OnClick', function()
		onClick(row.key)
	end)

	return button
end

function ns:CreateOrderedList(parent, width, onMove, onRemove)
	ns:ArgCheck(width, 2, 'number')
	ns:ArgCheck(onMove, 3, 'function', 'nil')
	ns:ArgCheck(onRemove, 4, 'function')

	local container = CreateFrame('Frame', nil, parent)
	container:SetWidth(width)

	local rowPool = {}

	local function MoveUp(key)
		onMove(key, -1)
	end

	local function MoveDown(key)
		onMove(key, 1)
	end

	local function GetRow(index)
		local row = rowPool[index]

		if row then
			return row
		end

		row = CreateFrame('Frame', nil, container)
		ns:SetSize(row, width, ORDERED_LIST_ROW_HEIGHT)

		row.Remove = CreateOrderedListButton(row, 'DELETE', onRemove)

		if onMove then
			row.Up = CreateOrderedListButton(row, 'UP', MoveUp)
			ns:SetPoint(row.Up, 'LEFT', row, 'LEFT', 0, 0)

			row.Down = CreateOrderedListButton(row, 'DOWN', MoveDown)
			ns:SetPoint(row.Down, 'LEFT', row.Up, 'RIGHT', ORDERED_LIST_BUTTON_GAP, 0)

			ns:SetPoint(row.Remove, 'LEFT', row.Down, 'RIGHT', ORDERED_LIST_BUTTON_GAP, 0)
		else
			ns:SetPoint(row.Remove, 'LEFT', row, 'LEFT', 0, 0)
		end

		row.Label = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
		row.Label:SetJustifyH('LEFT')
		row.Label:SetWordWrap(false)
		ns:SetPoint(row.Label, 'LEFT', row.Remove, 'RIGHT', ORDERED_LIST_LABEL_GAP, 0)
		ns:SetPoint(row.Label, 'RIGHT', row, 'RIGHT', 0, 0)

		rowPool[index] = row

		return row
	end

	local entries = {}
	local enabled = true

	local function Layout()
		local count = #entries
		local height = ORDERED_LIST_MIN_HEIGHT
		local color = enabled and NORMAL_FONT_COLOR or GRAY_FONT_COLOR
		local row

		for index = 1, count do
			row = GetRow(index)
			row.key = entries[index].key
			row.Label:SetText(entries[index].label)
			row.Label:SetTextColor(color:GetRGB())
			row:ClearAllPoints()
			ns:SetPoint(row, 'TOPLEFT', container, 'TOPLEFT', 0,
				-(index - 1) * (ORDERED_LIST_ROW_HEIGHT + ORDERED_LIST_ROW_GAP))
			if onMove then
				row.Up:SetEnabled(enabled and index > 1)
				row.Down:SetEnabled(enabled and index < count)
			end
			row.Remove:SetEnabled(enabled)
			row:Show()
		end

		for index = count + 1, #rowPool do
			rowPool[index]:Hide()
		end

		if count > 0 then
			height = count * ORDERED_LIST_ROW_HEIGHT + (count - 1) * ORDERED_LIST_ROW_GAP
		end

		container:SetHeight(height)
	end

	function container:SetEntries(newEntries)
		entries = newEntries
		Layout()
	end

	function container:SetEnabled(value)
		enabled = value
		Layout()
	end

	return container
end

--[[ namespace:CreateTabContainer(_parent_[, _height_]) ![](https://img.shields.io/badge/function-blue)
Creates the bordered content frame the settings window draws behind its category list and settings
list - the `Options_InnerFrame` atlas, which includes the vertical divider between the two columns.
Attach `namespace:CreateTabSystem` tabs to its top edge and lay the list and content out inside it.

`height` overrides the atlas' own height. The texture is drawn nine-sliced via
`SetTextureSliceMargins`, so the corners and the top/bottom border art keep their proportions at any
height and only the straight middle stretches. Blizzard's own margins are used when the atlas carries
`sliceData`, otherwise `TAB_CONTAINER_MARGIN` is assumed.

The *width* is deliberately not settable. The vertical divider sits in the slice's stretched middle,
so widening or narrowing the frame would move and smear it away from the list column's edge. The
settings panel is 920x724 with this anchored at `TOPLEFT (17, -64)`; matching those horizontal
numbers is what makes the art line up.

Usage:
```lua
local container = namespace:CreateTabContainer(frame, 454)
container:SetPoint('TOPLEFT', 17, -64)
```
--]]
local TAB_CONTAINER_ATLAS = 'Options_InnerFrame'
local TAB_CONTAINER_MARGIN = 24

function ns:CreateTabContainer(parent, height)
	local container = CreateFrame('Frame', nil, parent)

	local texture = container:CreateTexture(nil, 'OVERLAY', nil, 2)
	texture:SetAtlas(TAB_CONTAINER_ATLAS, TextureKitConstants.UseAtlasSize)
	texture:SetPoint('TOPLEFT')

	local info = C_Texture.GetAtlasInfo(TAB_CONTAINER_ATLAS)
	local slice = info and info.sliceData

	if slice then
		texture:SetTextureSliceMargins(slice.marginLeft, slice.marginTop, slice.marginRight,
			slice.marginBottom)
		texture:SetTextureSliceMode(slice.sliceMode)
	else
		texture:SetTextureSliceMargins(TAB_CONTAINER_MARGIN, TAB_CONTAINER_MARGIN,
			TAB_CONTAINER_MARGIN, TAB_CONTAINER_MARGIN)
	end

	if height then
		texture:SetHeight(height)
	end

	container.Frame = texture
	container:SetSize(texture:GetWidth(), texture:GetHeight())

	return container
end

--[[ namespace:CreateTextureButton(_parent_, _texture_, _onClick_) ![](https://img.shields.io/badge/function-blue)
Creates a button drawn from `texture`, with the same texture as an additive highlight and shifted
down-right while pressed. `onClick` is called with the button when clicked.

Usage:
```lua
local button = namespace:CreateTextureButton(parent, 'Interface\\AddOns\\MyAddon\\Media\\plus', function()
	ns:AddThing()
end)
button:SetSize(16, 16)
```
--]]
function ns:CreateTextureButton(parent, texture, onClick)
	ns:ArgCheck(texture, 2, 'string')
	ns:ArgCheck(onClick, 3, 'function')

	local button = CreateFrame('Button', nil, parent)
	button:SetNormalTexture(texture)
	button:SetPushedTexture(texture)
	button:SetHighlightTexture(texture, 'ADD')
	button:SetScript('OnClick', onClick)

	local pushed = button:GetPushedTexture()
	pushed:ClearAllPoints()
	pushed:SetPoint('TOPLEFT', 1, -1)
	pushed:SetPoint('BOTTOMRIGHT', 1, -1)

	return button
end

--[[ namespace:CreateDot(_parent_, _r_, _g_, _b_) ![](https://img.shields.io/badge/function-blue)
Creates a small round dot texture in the given color. Anchor it next to a label to mark a setting.

Usage:
```lua
local dot = namespace:CreateDot(row, 1, 0.82, 0)
dot:SetPoint('RIGHT', row.Label, 'LEFT', -4, 0)
```
--]]
local DOT_SIZE = 7
local ROUND_MASK = 'Interface\\CharacterFrame\\TempPortraitAlphaMask'

function ns:CreateDot(parent, r, g, b)
	ns:ArgCheck(r, 2, 'number')
	ns:ArgCheck(g, 3, 'number')
	ns:ArgCheck(b, 4, 'number')

	local dot = parent:CreateTexture(nil, 'OVERLAY')
	dot:SetColorTexture(r, g, b)
	dot:SetSize(DOT_SIZE, DOT_SIZE)

	local mask = parent:CreateMaskTexture()
	mask:SetTexture(ROUND_MASK, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
	mask:SetAllPoints(dot)
	dot:AddMaskTexture(mask)

	return dot
end

--[[ namespace:CreateIconButton(_parent_, _texture_, _onClick_[, _tooltip_][, _r_, _g_, _b_]) ![](https://img.shields.io/badge/function-blue)
Creates a 24x24 square button showing the icon file `texture`. Huddle ships `namespace.ICON_UNDO`,
`namespace.ICON_COPY` and `namespace.ICON_VISUAL`. `onClick` is called with the button when clicked.

`tooltip` is a string, or a function returning one, shown on hover.

The button carries `SetSelected(selected)`, which draws it pressed in, for toggles.

With `r`, `g`, `b` the icon is drawn as a solid fill in that color, cut to the shape of `texture`.

Usage:
```lua
local reset = namespace:CreateIconButton(row, namespace.ICON_UNDO, function()
	ns:ResetThing()
end, 'Reset to default', 1, 0.82, 0)
reset:SetPoint('RIGHT', -14, 0)
```
--]]
local ICON_BUTTON_SIZE = 24
local ICON_BUTTON_ICON_SIZE = 16
local ICON_BUTTON_ART = PANEL_ART_PATH .. 'common-button-tertiary-square-'

local function ShowIconButtonTooltip(button)
	local tooltip = button.tooltip

	GameTooltip:SetOwner(button, 'ANCHOR_RIGHT')
	GameTooltip_SetTitle(GameTooltip, type(tooltip) == 'function' and tooltip() or tooltip)
	GameTooltip:Show()
end

function ns:CreateIconButton(parent, texture, onClick, tooltip, r, g, b)
	ns:ArgCheck(texture, 2, 'string')
	ns:ArgCheck(onClick, 3, 'function')

	local button = CreateFrame('Button', nil, parent)
	button:SetSize(ICON_BUTTON_SIZE, ICON_BUTTON_SIZE)
	button:SetNormalTexture(ICON_BUTTON_ART .. 'normal')
	button:SetPushedTexture(ICON_BUTTON_ART .. 'pressed')
	button:SetHighlightTexture(ICON_BUTTON_ART .. 'hover')
	button:SetDisabledTexture(ICON_BUTTON_ART .. 'disabled')
	button:SetScript('OnClick', onClick)

	local icon = button:CreateTexture(nil, 'OVERLAY')
	icon:SetPoint('CENTER')
	icon:SetSize(ICON_BUTTON_ICON_SIZE, ICON_BUTTON_ICON_SIZE)

	if r then
		icon:SetColorTexture(r, g, b)

		local mask = button:CreateMaskTexture()
		mask:SetTexture(texture, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
		mask:SetAllPoints(icon)
		icon:AddMaskTexture(mask)
	else
		icon:SetTexture(texture)
	end

	button.Icon = icon

	function button:SetSelected(selected)
		self:SetNormalTexture(ICON_BUTTON_ART .. (selected and 'selected' or 'normal'))
	end

	if tooltip then
		button.tooltip = tooltip
		button:SetScript('OnEnter', ShowIconButtonTooltip)
		button:SetScript('OnLeave', GameTooltip_Hide)
	end

	return button
end

--[[ namespace:AlignButtons(_buttons_, _point_, _x_, _y_) ![](https://img.shields.io/badge/function-blue)
Lines up the shown `buttons` from right to left without gaps. The first shown button is placed at
`point`, `x`, `y` on its parent, each next one to the left of the previous. Hidden buttons take no space.

Call it again after showing or hiding a button.

Usage:
```lua
namespace:AlignButtons({ copy, resetDefault, resetShared }, 'TOPRIGHT', -36, -4)
```
--]]
local ALIGN_BUTTON_GAP = 4

function ns:AlignButtons(buttons, point, x, y)
	ns:ArgCheck(buttons, 1, 'table')
	ns:ArgCheck(point, 2, 'string')

	local previous

	for _, button in ipairs(buttons) do
		if button:IsShown() then
			button:ClearAllPoints()

			if previous then
				button:SetPoint('RIGHT', previous, 'LEFT', -ALIGN_BUTTON_GAP, 0)
			else
				button:SetPoint(point, x, y)
			end

			previous = button
		end
	end
end

--[[ namespace:CreatePlusButton(_parent_, _onClick_) ![](https://img.shields.io/badge/function-blue)
Same as `namespace:CreateMinusButton`, with the plus texture.
--]]
--[[ namespace:CreateMinusButton(_parent_, _onClick_) ![](https://img.shields.io/badge/function-blue)
Create a 16x16 `namespace:CreateTextureButton` with Huddle's own plus or minus texture.

Usage:
```lua
local button = namespace:CreatePlusButton(parent, function()
	ns:AddThing()
end)
```
--]]
local LIST_BUTTON_SIZE = 16

local function createListButton(parent, texture, onClick)
	local button = ns:CreateTextureButton(parent, PANEL_ART_PATH .. texture, onClick)
	button:SetSize(LIST_BUTTON_SIZE, LIST_BUTTON_SIZE)

	return button
end

function ns:CreatePlusButton(parent, onClick)
	return createListButton(parent, 'common-button-list-plus', onClick)
end

function ns:CreateMinusButton(parent, onClick)
	return createListButton(parent, 'common-button-list-minus', onClick)
end

--[[ namespace:CreateButton(_parent_, _text_, _onClick_) ![](https://img.shields.io/badge/function-blue)
Creates a standard `UIPanelButtonTemplate` button. `onClick` is called with the button when clicked.

Usage:
```lua
local button = namespace:CreateButton(parent, 'Reset', function()
	ns:ResetThings()
end)
button:SetPoint('TOPLEFT')
```
--]]
local BUTTON_WIDTH = 96
local BUTTON_HEIGHT = 22

function ns:CreateButton(parent, text, onClick)
	ns:ArgCheck(text, 2, 'string')
	ns:ArgCheck(onClick, 3, 'function')

	local button = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
	button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
	button:SetText(text)
	button:SetScript('OnClick', onClick)

	return button
end

--[[ namespace:CreateKeybindButton(_parent_, _binding_) ![](https://img.shields.io/badge/function-blue)
Creates a button that shows the key bound to the `binding` action (as named in Bindings.xml).
Left-click and press a key to bind it, right-click to clear it, Escape cancels. The binding is saved to
the current binding set, so it is the same one shown in the game's own Key Bindings panel.

Usage:
```lua
local button = ns:CreateKeybindButton(parent, 'CLICK MyAddOnButton:LeftButton')
button:SetPoint('TOPLEFT')
```
--]]
local KEYBIND_BUTTON_WIDTH = 160
local KEYBIND_BUTTON_HEIGHT = 22

local function UpdateKeybindText(button)
	BindingButtonTemplate_SetupBindingButton(GetBindingKey(button.binding), button)
end

local function StopKeybindListening(button)
	button:EnableKeyboard(false)
	button:SetScript('OnKeyDown', nil)
	button:SetSelected(false)
	UpdateKeybindText(button)
end

local function ClearKeybind(binding)
	local key1, key2 = GetBindingKey(binding)

	if key1 then
		SetBinding(key1, nil)
	end

	if key2 then
		SetBinding(key2, nil)
	end
end

local function OnKeybindKeyDown(button, input)
	if input == 'ESCAPE' then
		StopKeybindListening(button)
		return
	end

	local key = GetConvertedKeyOrButton(input)
	if IsKeyPressIgnoredForBinding(key) or InCombatLockdown() then
		return
	end

	ClearKeybind(button.binding)
	SetBinding(CreateKeyChordStringUsingMetaKeyState(key), button.binding)
	SaveBindings(GetCurrentBindingSet())
	StopKeybindListening(button)
end

local function OnKeybindClick(button, mouseButton)
	if InCombatLockdown() then
		return
	end

	if mouseButton == 'RightButton' then
		ClearKeybind(button.binding)
		SaveBindings(GetCurrentBindingSet())
		StopKeybindListening(button)
		return
	end

	button:SetSelected(true)
	button:SetText(PRESS_KEY_TO_BIND)
	button:EnableKeyboard(true)
	button:SetPropagateKeyboardInput(false)
	button:SetScript('OnKeyDown', OnKeybindKeyDown)
end

function ns:CreateKeybindButton(parent, binding)
	ns:ArgCheck(binding, 2, 'string')

	local button = CreateFrame('Button', nil, parent, 'KeyBindingFrameBindingButtonTemplate')
	button:SetSize(KEYBIND_BUTTON_WIDTH, KEYBIND_BUTTON_HEIGHT)
	button:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
	button:SetScript('OnClick', OnKeybindClick)
	button:SetScript('OnShow', UpdateKeybindText)
	button:SetScript('OnHide', StopKeybindListening)
	button.binding = binding
	UpdateKeybindText(button)

	return button
end
