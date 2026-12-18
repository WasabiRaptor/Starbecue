
sbq = {
	widgetScripts = {},
	getWidget = {},
	settingWidgets = {},
	settings = {},
	settingIdentifiers = {},
	lists = {}
}
local old = {
	init = init
}
storage = {}

require("/scripts/any/SBQ_RPC_handling.lua")
require("/scripts/any/SBQ_util.lua")
require("/scripts/any/SBQ_settings.lua")

local _Settings = sbq._Settings
_Settings.updated = {}
function _Settings.updated.any()
end
local _Upgrades = sbq._Upgrades
_Upgrades.updated = {}
function _Upgrades.updated.any()
end

function sbq.playErrorSound()
	pane.playSound("/sfx/interface/clickon_error.ogg")
end
function sbq.widgetSettingIdentifier(w)
	return sbq.concatStrings(w.setting, w.groupName, w.groupKey)
end
function sbq.concatStrings(...)
	local res = ""
	for _, v in ipairs({...}) do
		res = res..(v or "")
	end
	return res
end
function sbq.entityId()
	return (pane.sourceEntity() == 0 and player.id()) or pane.sourceEntity()
end
---@diagnostic disable: undefined-global
local mg = metagui ---@diagnostic disable-line: undefined-global
local widgets = mg.widgetTypes
local mkwidget = mg.mkwidget

function init()
	function mg.setTitle(s)
		mg.cfg.title = mg.formatText(s)
		mg.queueFrameRedraw()
	end
	-- doing this early just because I can
	mg.cfg = config.getParameter("___") -- window config
	mg.inputData = mg.cfg.inputData -- alias

	sbq.config = root.assetJson("/sbq.config")
	sbq.pronouns = root.assetJson("/sbqPronouns.config")
	sbq.strings = root.assetJson("/sbqStrings.config")
	sbq.gui = root.assetJson("/sbqGui.config")
	for k, v in pairs((mg.inputData or {}).sbq or {}) do
		sbq[k] = v
	end
	sbq.settings = sbq._Settings.new(sbq.settingsConfig or {}, sbq.storedSettings, world.entityType(sbq.entityId()))
	sbq.upgrades = sbq._Upgrades.new(sbq.storedUpgrades)
	sbq.upgrades:apply(sbq.settings)

	old.init()
end

local scrollMode = {true,true} -- local thing to the other one, which is dumb
-- first off, modify textBox to actually use given size
function widgets.textBox:preferredSize() return self.explicitSize or { 96, 14 } end

function mg.formatText(str)
	if not str then return nil end
	if str:sub(1, 1) == ":" then
		str = sbq.getString(str)
	end
	local colorSub = {
	  ["^accent;"] = string.format("^#%s;", mg.getColor("accent")),
	}
	str = string.gsub(str, "(%b^;)", colorSub)
	return str
end

function mg.toolTip(inp)
	-- convert an array of strings into a single string
	if type(inp) == "table" and type(inp[1]) == "string" then
		for i, v in ipairs(inp) do
			inp[i] = mg.formatText(v)
		end
		inp = table.concat(inp, "\n")
	end
	if type(inp) ~= "string" then return inp end -- assume returning preconstructed table
	if type(inp) == "string" then
		inp = mg.formatText(inp)
	end
	return theme.toolTip(inp)
end

widgets.sbqSetting = mg.proto(mg.widgetBase, {
	widgetType = "sbqSetting"
})

function widgets.sbqSetting:init(base, param)
	param.setting = param.setting or self.parent.setting
	param.groupName = param.groupName or self.parent.groupName
	param.groupKey = param.groupKey or self.parent.groupKey

	local defaultSetting = sbq.settings.defaultSettings[param.setting]
	local errorString
	if param.groupName and param.groupKey then
		if not sbq.settings.defaultSettings[param.groupName] then
			return sbq.logError("undefined setting group: ".. param.groupName)
		end
		if not sbq.settings.defaultSettings[param.groupName][param.groupKey] then
			return sbq.logError("undefined setting group entry: ".. param.groupName.."."..param.groupKey)
		end
		defaultSetting = sbq.settings.defaultSettings[param.groupName][param.groupKey][param.setting]
		if defaultSetting == nil then errorString = (string.format("Setting '%s.%s.%s' has no defined default", param.groupName, param.groupKey, param.setting)) end
	else
		if defaultSetting == nil then errorString = (string.format("Setting '%s' has no defined default", param.setting)) end
	end
	param.toolTip = mg.formatText(param.toolTip or sbq.strings[param.setting.."Tip"])
	param.settingType = type(defaultSetting)

	if sbq.gui.settingWidgets[param.setting] then
		local tried = {}
		local key = param.setting
		while not tried[key] do
			tried[key] = true
			if type(sbq.gui.settingWidgets[key]) == "string" then
				if sbq.widgetScripts[sbq.gui.settingWidgets[key]] then
					param = sbq.widgetScripts[sbq.gui.settingWidgets[key]](param)
				else
					key = sbq.gui.settingWidgets[key]
				end
			else
				param = sb.jsonMerge(param, sbq.replaceConfigTags(sbq.gui.settingWidgets[key], sb.jsonMerge({groupKey = param.groupKey, groupName = param.groupName, setting = param.setting}, param.configTags)))
			end
			if not param then break end
			key = param.nextSettingKey or key
			if not key then break end
		end
	else
		if errorString then sbq.logError(errorString) end
		param = sb.jsonMerge(param, sbq.gui.defaultSettingTypeWidgets[param.settingType] or sbq.gui.defaultSettingTypeWidgets.invalidType)
	end
	if param then
		if param.makeLabel then
			param = { type = "layout", id = sbq.widgetSettingIdentifier(param).."Layout", expandMode = {1,0}, mode = "horizontal", children = {
				param,
				{ type = "label", id = sbq.widgetSettingIdentifier(param).."Label", text = ":"..param.setting, width = param.labelWidth}
			} }
		end
		self.parent:addChild(param)
	end
	self.id = nil
	self:delete()
end

----- modified tabField -----

local tabHeight = 16

local function evContentsTabChanged(self, tab)
	if self.tab.parent == tab.parent then
		self:setVisible(self.tab == tab)
	end
end

local function evTabSelect(self)
	local tf = self.tab.parent
	local old = tf.currentTab
	tf.currentTab = self.tab
	tf:pushEvent("tabChanged", self.tab, old)
	mg.startEvent(tf.onTabChanged, tf, self.tab, old)

	self.tab:onSelect()
end

function widgets.tabField:update(dt)
end

function widgets.tabField:doUpdate(dt)
	self:update(dt)
	for i, subTab in ipairs((self.currentTab or {}).subTabFields or {}) do
		subTab:doUpdate(dt)
	end
	if self.currentTab then
		self.currentTab:update(dt)
	end
end

local tabProto = {}
local tabMt = { __index = tabProto }

function tabProto:setTitle(txt, icon)
	self.titleWidget:setText(txt or tab.id)
	if icon ~= nil then
		self.iconWidget:setFile(icon or nil)
		self.iconWidget:setVisible(not not icon)
	end
end

function tabProto:setColor(c)
	self.tabWidget.color = c
	self.tabWidget:queueRedraw()
end

function tabProto:setVisible(b)
	self.tabWidget:setVisible(b)
end

function tabProto:select()
	self.tabWidget:select()
end

function tabProto:onSelect()
end

function tabProto:update(dt)
end

function widgets.tabField:newTab(param)
	local tab = setmetatable({ parent = self, id = param.id or sb.makeUuid() }, tabMt)
	self.tabs[tab.id] = tab

	-- set up tab widget itself
	tab.tabWidget = self.tabScroll.children[1]:addChild { type = "listItem",
		size = (self.layout == "vertical" and { self.tabWidth, tabHeight } or nil),
		expandMode = self.layout == "vertical" and { 1, 0 } or { 0, 0 }, padding = 0, buttonLike = true,
		visible = param.visible }
	tab.tabWidget.children[1]:addChild { type = "spacer", size = { 0, tabHeight } } -- manual padding
	tab.iconWidget = tab.tabWidget.children[1]:addChild { type = "image", size = { tabHeight, tabHeight }, visible = false }
	tab.titleWidget = tab.tabWidget.children[1]:addChild { type = "label", inline = true }
	tab.tabWidget.children[1]:addChild { type = "spacer", size = { 0, tabHeight } } -- manual padding
	tab.tabWidget.tabStyle = self.layout -- set style var
	tab.tabWidget.color = param.color

	-- populate title and contents
	tab:setTitle(param.title, param.icon)
	tab.contents = mg.createImplicitLayout(param.contents, self.stack, { mode = "vertical", visible = false })

	-- hook up events
	tab.tabWidget.tab = tab
	tab.tabWidget.onSelected = evTabSelect
	tab.contents.tab = tab
	tab.contents:subscribeEvent("tabChanged", evContentsTabChanged)

	if (not self.currentTab) and (not self.noFocusFirstTab) and (param.visible ~= false) then tab:select() end
	return tab
end

----- slider -----

widgets.sbqSlider = mg.proto(mg.widgetBase, {
	expandMode = {1, 0}, -- will expand horizontally, but not vertically
	widgetType = "slider"
})

function widgets.sbqSlider:init(base, param)
	self.expandMode = param.expandMode
	self.textToolTips = param.textToolTips
	self.snapOnly = param.snapOnly
	self.explicitSize = param.size
	self.inverted = param.inverted
	self.percent = param.percent
	self.min = param.min
	self.max = param.max
	self.script = param.script

	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey

	if self.script then
		function self:onChange(index, value)
			sbq.widgetScripts[self.script]( value, self.handles[index].setting, self.handles[index].groupName, self.handles[index].groupKey)
		end
	end

	if param.inline then self.expandMode = {0, 0} end
	if param.expand then self.expandMode = {2, 0} end

	self.notches = param.notches or {}
	local min = param.min
	local max = param.max
	if type(param.max) == "string" then
		max = sbq.settings.read[param.max] or sbq.settings.defaultSettings[param.max] or 1
	end
	if type(param.min) == "string" then
		min = sbq.settings.read[param.min] or sbq.settings.defaultSettings[param.min] or 0
	end

	if not param.notches and min and max then
		for i = math.ceil(min), math.floor(max) do
			table.insert(self.notches, i)
		end
		if self.notches[1] ~= min then
			table.insert(self.notches, 1, min)
		end
		if self.notches[#self.notches] ~= max then
			table.insert(self.notches, max)
		end
	end
	if #self.notches < 2 or self.notches[1] >= self.notches[#self.notches] then
		sb.logError("Slider with invalid min/max! id: " .. self.id)
	end

	self.handles = param.handles or {{value = param.value or self.notches[1], toolTip = param.toolTip, locked = param.locked or param.disabled or false}}
	if #self.handles < 1 then
		sb.logError("Slider with no handles! id: " .. self.id)
	end
	for i, h in ipairs(self.handles) do
		h.setting = h.setting or self.setting
		if h.setting then
			local defaultSetting = sbq.settings.defaultSettings[h.setting]
			if (h.groupName and h.groupKey) then
				defaultSetting = sbq.settings.defaultSettings[h.groupName][h.groupKey][h.setting]
			elseif (self.groupKey and self.groupName) and not (h.groupName or h.groupKey) then
				h.groupName = self.groupName
				h.groupKey = self.groupKey
				defaultSetting = sbq.settings.defaultSettings[self.groupName][self.groupKey][h.setting]
			end
			h.value = defaultSetting
			sbq.settingWidgets[sbq.widgetSettingIdentifier(h)] = self
			sbq.settingIdentifiers[sbq.widgetSettingIdentifier(h)] = { h.setting, h.groupName, h.groupKey }
			if not self.id then self.id = sbq.widgetSettingIdentifier(h) end
		end
		if not h.value then
			sb.logError("Slider handle with no value! id: " .. self.id .. ", index: " .. i)
		end
		if self.inverted then
			h.value = (self.notches[#self.notches] - h.value)
		end
		if not h.toolTip then
			h.toolTip = ""
		end
		if h.locked == nil then
			h.locked = false
		end
	end

	self.backingWidget = mkwidget(base, {type = "canvas"})
	self.image = "/metagui/sbq/slider_handles.png"
	self.mouseIsOver = false
	self.redraw = true
end

function widgets.sbqSlider:minSize() return {16, 16} end
function widgets.sbqSlider:preferredSize() return self.explicitSize or { 64, 16 } end

function widgets.sbqSlider:updateGeometry(noApply)
	self.redraw = true
end

function widgets.sbqSlider:draw()
	-- update every frame while mouse is nearby

	local f = (self.size[1] - 16) / (self.notches[#self.notches] - self.notches[1])
	local s = self.notches[1] - 8 / f
	local m = self.size[2] / 2

	local last = self.current
	if not self:hasMouse() then -- don't change hover focus if currently dragging
		if self.mouseIsOver then
			local rmp = self:relativeMousePosition()
			local best = 1
			local dist = math.huge
			for i, h in ipairs(self.handles) do
				local d = rmp[1] - math.min(self.size[1], math.max(0, f * (h.value - s)))
				if math.abs(d) < dist and true or (math.abs(d) == dist and d > 0) then
					best = i
					dist = math.abs(d)
				end
			end
			last = self.current
			if dist < 6 then
				self.current = best
			else
				self.current = nil
			end
		else
			self.current = nil
		end
	end

	if self.mouseIsOver or self.current then
		self:queueRedraw() -- check mouse next frame too
	end

	if not self.redraw and not self:hasMouse() and self.current == last then
		return
	end
	self.redraw = false

	-- actually draw only if something changed

	local c = widget.bindCanvas(self.backingWidget)
	c:clear()

	local darkColor = { 0, 0, 0 }

	local lightColor = { 128, 128, 128 }

	if #self.handles > 1 then
		c:drawLine({8, m}, {self.size[1] - 8, m}, darkColor, 4)
		c:drawLine({math.floor(f * (self.handles[1].value - s)), m}, {math.floor(f * (self.handles[#self.handles].value - s)), m}, lightColor, 4)
	else
		c:drawLine({8, m}, {self.size[1] - 8, m}, lightColor, 4)
	end

	for i, n in ipairs(self.notches) do
		local color = lightColor
		if #self.handles > 1 and (n < self.handles[1].value or n > self.handles[#self.handles].value) then
			color = darkColor
		end
		if i == 1 then
			c:drawLine({math.floor(f * (n - s)), m - 5}, {math.floor(f * (n - s)), m + 5}, color, 4)
		elseif i == #self.notches then
			c:drawLine({math.floor(f * (n - s)) + 1, m - 5}, {math.floor(f * (n - s)) + 1, m + 5}, color, 4)
		else
			c:drawLine({math.floor(f * (n - s)) + 0.5, m - 3}, {math.floor(f * (n - s)) + 0.5, m + 3}, color, 2)
		end
	end

	if #self.handles > 1 then
		c:drawImage(self.image..":min"..(self.handles[1].locked and ".locked" or self.current == 1 and ".hover" or ""), {math.min(self.size[1], math.max(0, math.floor(f * (self.handles[1].value - s)))), m}, 1, {255, 255, 255}, true)
		c:drawImage(self.image..":max"..(self.handles[#self.handles].locked and ".locked" or self.current == #self.handles and ".hover" or ""), {math.min(self.size[1], math.max(0, math.floor(f * (self.handles[#self.handles].value - s)))), m}, 1, {255, 255, 255}, true)
		for i = 2, #self.handles - 1 do
			c:drawImage(self.image..":val"..(self.handles[i].locked and ".locked" or self.current == i and ".hover" or ""), {math.min(self.size[1], math.max(0, math.floor(f * (self.handles[i].value - s)))), m}, 1, {255, 255, 255}, true)
		end
	else
		c:drawImage(self.image..":val"..(self.handles[1].locked and ".locked" or self.current == 1 and ".hover" or ""), {math.min(self.size[1], math.max(0, math.floor(f * (self.handles[1].value - s)))), m}, 1, {255, 255, 255}, true)
	end
end

function widgets.sbqSlider:onMouseEnter()
	self.mouseIsOver = true
	mg.toolTip()
	self:queueRedraw()
end
function widgets.sbqSlider:onMouseLeave()
	self.mouseIsOver = false
	self:queueRedraw()
end

function widgets.sbqSlider:isMouseInteractable() return true end
function widgets.sbqSlider:onMouseButtonEvent(btn, down)
	if down and not self:hasMouse() and self.current then
		self:captureMouse(btn)
		self.changed = false
		self.snap = (btn == 0 or self.snapOnly) -- right click to prevent snapping to notches
		return true
	elseif btn == self:mouseCaptureButton() then
		self.redraw = true
		if self.changed then
			self:onChange(self.current, (self.inverted and (self.notches[#self.notches] - self.handles[self.current].value)) or self.handles[self.current].value)
		end
		self:releaseMouse()
		self:queueRedraw()
		return true
	end
end
function widgets.sbqSlider:onCaptureMouseMove(delta)
	if delta[1] == 0 or not self.current or not self.handles[self.current].value then return end
	if self.handles[self.current].locked then mg.toolTip() return end

	if not self.changed then
		-- local d = (delta[1] > 0) and 1 or -1
		-- while self.handles[self.current].value == (self.handles[self.current + d] or {}).value and not (self.handles[self.current + d] or {}).locked do
		--	 self.current = self.current + d
		-- end
		self.changed = true
	end

	local f = (self.size[1] - 16) / (self.notches[#self.notches] - self.notches[1])
	local s = self.notches[1] - 8 / f
	local v = self:relativeMousePosition()[1] / f + s

	if self.snap then
		local best = v
		local dist = math.huge
		for i, n in ipairs(self.notches) do
			if math.abs(n - v) < dist then
				best = n
				dist = math.abs(n - v)
			end
		end
		if dist * f < 5 or self.snapOnly then
			v = best
		end
	end

	local min = (self.handles[self.current - 1] or {}).value or self.notches[1]
	local max = (self.handles[self.current + 1] or {}).value or self.notches[#self.notches]
	if v < min then
		v = min
	end
	if v > max then
		v = max
	end
	self.handles[self.current].value = v
	mg.toolTip()
end
function widgets.sbqSlider:getToolTip()
	if self.current and self.handles[self.current].toolTip then
		if self.textToolTips then
			local closest, index = getClosestValue(self.handles[self.current].value, self.notches)
			if self.textToolTips[index] then return mg.formatText(self.handles[self.current].toolTip) .. "\n" .. mg.formatText(self.textToolTips[index]) end
		end
		local value = (math.floor(self.handles[self.current].value * 100 + 0.5) / 100)
		if self.percent then
			value = math.floor(value * 100)
		end
		if self.integer then
			value = math.floor(value)
		end
		return mg.formatText(self.handles[self.current].toolTip) .. "\n"..sbq.getString(":value")..": " .. value .. (self.percent and "%" or "")
	else
		return nil
	end
end

function widgets.sbqSlider:onChange(index, value) end

----- fill bar -----

widgets.sbqFillbar = mg.proto(mg.widgetBase, {
	expandMode = {1, 0},
	widgetType = "sbqFillbar"
})

function widgets.sbqFillbar:init(base, param)
	self.expandMode = param.expandMode
	if param.inline then self.expandMode = {0, 0} end
	if param.expand then self.expandMode = {2, 0} end

	self.backingWidget = mkwidget(base, {type = "canvas"})
	self.color = param.color or {200, 100, 100}
	self.background = param.background or {0, 0, 0}
	self.value = param.value or 0.5
	self.max = param.max or 1
end

function widgets.sbqFillbar:minSize() return {16, 8} end
function widgets.sbqFillbar:preferredSize() return { 64, 8 } end

local function subColor(color1, color2)
	return { math.max(color1[1] - color2[1],0), math.max(color1[2] - color2[2],0), math.max(color1[3] - color2[3],0) }
end
local function addColor(color1, color2)
	return { math.min(color1[1] + color2[1], 255), math.min(color1[2] + color2[2],255), math.min(color1[3] + color2[3],255) }
end

function widgets.sbqFillbar:draw()
	local c = widget.bindCanvas(self.backingWidget)
	c:clear()

	local outlineColor = {128, 128, 128}

	c:drawRect({ 1, 0, self.size[1]-1, 1 }, outlineColor)
	c:drawRect({ 1, self.size[2] - 1, self.size[1]-1, self.size[2] }, outlineColor)

	c:drawRect({ 0, 1, 1, self.size[2]-1}, outlineColor)
	c:drawRect({ self.size[1], 1, self.size[1] - 1, self.size[2] - 1 }, outlineColor)

	local fillRect = { 1, 1, math.max(1,(self.size[1] - 1) * self.value / self.max), self.size[2] - 1 }

	c:drawRect({ 1, 1, self.size[1] - 1, self.size[2] - 1 }, self.background)
	c:drawRect(fillRect, subColor(self.color, { 40, 30, 20 }))
	local x1, x2 = math.min(fillRect[1] + 1, fillRect[3]), math.max(fillRect[3] - 1, fillRect[1])
	c:drawRect({ x1, fillRect[2] + 1, x2, fillRect[4] - 1 }, self.color)
	c:drawRect({ x1, fillRect[4]-1, x2, fillRect[4]-2 }, addColor(self.color, {40,30,20}))
end

function widgets.sbqFillbar:setValue(value)
	self.value = value
	self:draw()
end


function widgets.sbqFillbar:isMouseInteractable() return false end
function widgets.sbqFillbar:getToolTip()
	return self.toolTip .. ": " .. self.value .. " / " .. self.max
end

----- icon check box -----

widgets.sbqCheckBox = mg.proto(widgets.button, {
	expandMode = { 0, 0 }, -- fixed size
	checked = false,
})

local broadcastLevel = 2
local hRadioFind = {} -- empty table as private event handle
local hRadioValueFind = {}

function widgets.sbqCheckBox:init(base, param)
	self.icon = param.icon
	self.state = "idle"
	self.backingWidget = mkwidget(base, { type = "canvas" })
	self.checked = param.checked
	self.radioGroup = param.radioGroup
	self.value = param.value
	self.script = param.script

	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey

	self.toolTipChecked = param.toolTipChecked

	self.explicitSize = param.size

	self.drawables = param.drawables
	if not self.drawables and self.icon then
		self.drawables = {
			{ image = self.icon }
		}
	end
	self:setIconDrawables(self.drawables, param.checkedDrawables, param.pressedDrawables, param.lockedDrawables)

	if self.setting then
		sbq.settingIdentifiers[sbq.widgetSettingIdentifier(self)] = { self.setting, self.groupName, self.groupKey }
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
		local defaultSetting = sbq.settings.defaultSettings[param.setting]
		if param.groupName and param.groupKey then
			defaultSetting = sbq.settings.defaultSettings[param.groupName][param.groupKey][param.setting]
		end
		if type(defaultSetting) == "boolean" then
			self.checked = defaultSetting
		end
	end
	if self.script then
		function self:onClick()
			sbq.widgetScripts[self.script](self.value or self.checked, self.setting or self.id, self.groupName,
				self.groupKey)
		end
	end
	self:subscribeEvent("radioButtonChecked", function(self, btn)
		if btn ~= self and btn.radioGroup == self.radioGroup then
			self.checked = false
			self:queueRedraw()
		end
	end)
	self:subscribeEvent("radioButtonLocked", function(self, btn, locked)
		if btn ~= self and btn.radioGroup == self.radioGroup then
			self.locked = locked
			self:queueRedraw()
		end
	end)
	self:subscribeEvent(hRadioFind, function(self, group)
		if self.radioGroup == group and self.checked then return self end
	end)
	self:subscribeEvent(hRadioValueFind, function(self, group, val)
		if self.radioGroup == group and self.value == val then return self end
	end)
end

function widgets.sbqCheckBox:setIconDrawables(drawables, checked, pressed, locked)
	self.drawables = drawables
	self.pressedDrawables = pressed
	if not self.pressedDrawables then
		self.pressedDrawables = {}
		for _, v in ipairs(self.drawables or {}) do
			if v.image then
				local newDrawable = copy(v)
				newDrawable.image = newDrawable.image .. "?brightness=-50"
				table.insert(self.pressedDrawables, newDrawable)
			else
				table.insert(self.pressedDrawables, v)
			end
		end
	end
	self.lockedDrawables = locked
	if not self.lockedDrawables then
		self.lockedDrawables = {}
		for _, v in ipairs(self.drawables or {}) do
			if v.image then
				local newDrawable = copy(v)
				newDrawable.image = newDrawable.image .. "?saturation=-100"
				table.insert(self.lockedDrawables, newDrawable)
			else
				table.insert(self.lockedDrawables, v)
			end
		end
	end
	self.checkedDrawables = checked
	if not self.checkedDrawables then
		self.checkedDrawables = {}
		for _, v in ipairs(self.drawables or {}) do
			if v.image then
				local newDrawable = copy(v)
				newDrawable.image = newDrawable.image .. "?border=1;FFFFFFFF;FFFFFF88"
				table.insert(self.checkedDrawables, newDrawable)
			else
				table.insert(self.checkedDrawables, v)
			end
		end
	end
end

function widgets.sbqCheckBox:preferredSize()
	if self.explicitSize then return
		self.explicitSize
	elseif self.icon then
		local size = rect.size(root.nonEmptyRegion(self.icon))
		return {size[1]+2, 12}
	else
		return { 12, 12 }
	end
end

function widgets.sbqCheckBox:draw()
	local c = widget.bindCanvas(self.backingWidget)
	local pos = vec2.mul(c:size(), 0.5)


	if self.drawables then
		c:clear()
		local drawables
		if self.locked then
			drawables = (self.checked and self.checkedDrawables or self.lockedDrawables)
		elseif self.state == "press" then
			drawables = (self.pressedDrawables)
		else
			drawables = (self.checked and self.checkedDrawables or self.drawables)
		end
		c:drawDrawables(drawables, pos)
	else
		theme.drawCheckBox(self)
	end
	if self.locked and not (self.icon and self.checked) then
		c:drawImage(self.checked and "/interface/scripted/sbq/lockedEnabled.png?multiply=FFFFFFBD" or "/interface/scripted/sbq/lockedDisabled.png?multiply=FFFFFFBD", pos, 1, nil, true )
	end
end

function widgets.sbqCheckBox:onMouseEnter()
	self.state = "hover"
	self:queueRedraw()
	--theme.onButtonHover(self)
end

function widgets.sbqCheckBox:onMouseButtonEvent(btn, down, shift, cntrl, alt)
	if btn == 0 then -- left button
		if self.locked then return end
		if down then
			self.state = "press"
			self:captureMouse(btn)
			self:queueRedraw()
			theme.onCheckBoxClick(self)
		elseif self.state == "press" then
			self.state = "hover"
			if self.radioGroup then
				if not self.checked then
					self.checked = true
					self:wideBroadcast(broadcastLevel, "radioButtonChecked", self)
				end
			else
				self.checked = not self.checked
			end
			self:releaseMouse()
			self:queueRedraw()
			mg.startEvent(self.onClick, self)
		end
		return true
	end
end

function widgets.sbqCheckBox:setChecked(b)
	if b and self.radioGroup and not self.checked then
		self.checked = true -- set before event
		self:wideBroadcast(broadcastLevel, "radioButtonChecked", self)
	end
	self.checked = b
	self:queueRedraw()
end

function widgets.sbqCheckBox:setLocked(locked)
	if self.radioGroup and locked ~= self.locked then
		self.locked = locked -- set before event
		self:wideBroadcast(broadcastLevel, "radioButtonLocked", self, locked)
	end
	self.locked = locked
	self:queueRedraw()
end

function widgets.sbqCheckBox:getGroupChecked()
	if not self.radioGroup then return nil end
	if self.checked then return self end
	return self:wideBroadcast(broadcastLevel, hRadioFind, self.radioGroup)
end

function widgets.sbqCheckBox:getGroupValue()
	local c = self:getGroupChecked()
	if c then return c.value end
	return nil -- explicit nil
end

function widgets.sbqCheckBox:findValue(val)
	if not self.radioGroup then return nil end
	if self.value == val then return self end
	return self:wideBroadcast(broadcastLevel, hRadioValueFind, self.radioGroup, val)
end

function widgets.sbqCheckBox:selectValue(val)
	local c = self:findValue(val)
	if c then c:setChecked(true) end
	return c -- might as well
end

function widgets.sbqCheckBox:getToolTip()
	return (self.checked and self.toolTipChecked) or self.toolTip
end

----- other functions -----

local lastMenu
function mg.dropDownMenu(m, columns, w, h, s, align)
	if type(m) ~= "table" or not m[1] then return nil end -- invalid argument passed
	if lastMenu and lastMenu.dismiss then lastMenu.dismiss() end
	local menuId = "dropDownMenu:" .. sb.makeRandomSource():randu64()
	local cfg = {
		style = "contextMenu", scripts = {"/metagui/sbq/dropDownMenu.lua"}, menuId = menuId,
		forceTheme = mg.cfg.theme, accentColor = mg.cfg.accentColor, -- carry over theme and accent color
		children = { { mode = "vertical", spacing = s or 0 } },
		dismissable = config.getParameter("dismissable"),
		paneLayer = config.getParameter("paneLayer")
	}
	local height, width = 0, 0
	local hooks = {}
	local rowHeights = {}
	local colWidths = {}

	-- and build
	for i, mi in ipairs(m) do
		if mi == "separator" or mi == "-" then
			local insertRow = math.floor((i-0.1) / columns) + 1
			local insertOffset = 1
			if not cfg.children[insertRow + insertOffset] then
				cfg.children[insertRow + insertOffset] = {}
			end
			rowHeights[insertRow] = math.max((rowHeights[insertRow] or 0), 3)
			local col = ((i +(columns-1)) % columns) + 1
			colWidths[col] = math.max(colWidths[col] or 0, 0)
			table.insert(cfg.children[insertRow + insertOffset], {type = "layout", expandMode = {1,0}, size = {0, 3}})
		elseif type(mi) == "table" then
			local itemId = "item:" .. sb.makeRandomSource():randu64()
			local size = { w or 100, h or 12 }
			if type(mi[1]) == "string" then
				size = vec2.add(mg.measureString(mi[1], w or 100), 4)
				mi[1] = { type = "label", text = mi[1], align = align or "center" }
			else
				size = mi[1].size or size
			end

			local insertRow = math.floor((i-0.1) / columns) + 1
			local insertOffset = 1
			if not cfg.children[insertRow + insertOffset] then
				cfg.children[insertRow + insertOffset] = {}
			end

			rowHeights[insertRow] = math.max((rowHeights[insertRow] or 0), size[2])
			local col = ((i +(columns-1)) % columns) + 1
			colWidths[col] = math.max(colWidths[col] or 0, size[1])

			table.insert(cfg.children[insertRow + insertOffset], {
				type = "menuItem", id = itemId, size = size, toolTip = mi[3], children = {
					mi[1]
				}
			})
			local f = mi[2] or function() end
			hooks[itemId] = function() mg.startEvent(f) end
		end
	end
	for _, v in ipairs(rowHeights) do
		height = height + v
	end
	width = math.max(table.unpack(colWidths)) * #colWidths

	local bm = theme.metrics.borderMargins.contextMenu
	cfg.size = {width, height}
	local calcSize = {width + bm[1] + bm[3], height + bm[2] + bm[4]}
	local pushIn = -((bm[1] + bm[2]) / 2 + 2)
	local position = vec2.add(vec2.mul(vec2.add(mg.windowPosition, mg.mousePosition), {1, -1}), {-bm[1] - pushIn, calcSize[2] - bm[2] - pushIn} )

	cfg.anchor = { "bottomLeft",
		{position[1]-(calcSize[1]/2), math.min(0,position[2]-4)}
	}
	theme.modifyContextMenu(cfg) -- give theme a chance to edit whatever it likes
	mg.ipc[menuId] = hooks
	lastMenu = hooks
	player.interact("ScriptPane", { gui = { }, scripts = {"/metagui/sbq/build.lua"}, config = cfg }, 0)
end
function mg.preyDialogueText(eid, pos, text, sound, speed, volume, id, lifetime)
	if not pos or not text or text == "" then return nil end -- invalid argument passed
	local menuId = "preyDialogueText:" .. (id or sb.makeRandomSource():randu64())
	local cfg = {
		style = "contextMenu", scripts = {"/metagui/sbq/dismissTimer.lua", "/metagui/sbq/scrollText.lua"}, menuId = menuId,
		forceTheme = mg.cfg.theme, accentColor = mg.cfg.accentColor, -- carry over theme and accent color
		children = { { type = "label", id = "dialogueLabel", text = "" } },
		dismissable = config.getParameter("dismissable"),
		paneLayer = config.getParameter("paneLayer"),
		lifetime = math.max(lifetime, sbq.config.preyDialogueDismissTime),
		text = text,
		textSound = sound,
		speed = speed,
		volume = volume,
		autoDismissRadius = 1000,
		dismissPaneFromSourceEntity = false,
	}

	local bm = theme.metrics.borderMargins.contextMenu
	local width, height = table.unpack(mg.measureString(text, sbq.gui.preyDialogueWidth))
	cfg.size = {width,height}
	local calcSize = {width + bm[1] + bm[3], height + bm[2] + bm[4]}
	local pushIn = -((bm[1] + bm[2]) / 2 + 2)

	local position = vec2.add(pos, {-bm[1] - pushIn, calcSize[2] - bm[2] - pushIn} )
	cfg.anchor = {
		"bottomRight",
		{position[1], math.min(0,position[2])}
	}
	theme.modifyContextMenu(cfg) -- give theme a chance to edit whatever it likes

	player.interact("ScriptPane", { dismissPaneFromSourceEntity = false, gui = { }, scripts = {"/metagui/sbq/build.lua"}, config = cfg }, eid or 0)
end

mg.registerUninit(function() -- close any paired menus when this pane closes
	if lastMenu and lastMenu.dismiss then lastMenu.dismiss() end
end)

function getClosestValue(x, list)
	local closest
	local closestKey
	local closestDiff = math.huge
	for k, v in ipairs(list) do
		diff = math.abs(v - x)
		if diff <= closestDiff then
			closestDiff = diff
			closest = v
			closestKey = k
		end
	end
	return closest, closestKey
end

-- text box ----------------------------------------------------------------------------------------------------------------------------------
widgets.sbqTextBox = mg.proto(mg.widgetBase, {
	expandMode = {1, 0},

	text = "", textWidth = 0,
	caption = "",
	cursorPos = 0,
	scrollPos = 0,
	frameWidth = 4,
})

local ptLast = '^(.*%W+)%w%w-%W-$'
local ptNext = '^%W-%w%w-(%W+.*)$'

function widgets.sbqTextBox:init(base, param)
	self.caption = param.caption
	self.color = param.color

	self.expandMode = param.expandMode
	if param.inline then self.expandMode = {0, 0} end
	if param.expand then self.expandMode = {2, 0} end

	self.backingWidget = mkwidget(base, { type = "canvas" })
	self.subWidgets = { content = mkwidget(base, { type = "canvas" }) }

	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey
	self.settingType = param.settingType or "string"
	self.script = param.script
	self.groupName = param.groupName
	self.min = param.min
	self.max = param.max
	self.toolTip = mg.formatText(param.toolTip)

	if self.setting then
		sbq.settingIdentifiers[sbq.widgetSettingIdentifier(self)] = {self.setting, self.groupName, self.groupKey}
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
		local defaultSetting = sbq.settings.defaultSettings[param.setting]
		if param.groupName and param.groupKey then
			defaultSetting = sbq.settings.defaultSettings[param.groupName][param.groupKey][param.setting]
		end
		param.text = tostring(defaultSetting)
		self.settingType = type(defaultSetting)
		if self.settingType == "table" then
			param.text = sb.printJson(defaultSetting)
		end
	end

	if self.script then
		function self:onEnter()
			if self.settingType == "number" then
				local number = tonumber(self.text)
				if type(number) == "number" then
					local max = self.max or math.huge
					local min = self.min or -math.huge
					if type(max) == "string" then
						max = sbq.settings.read[max]
					end
					if type(min) == "string" then
						min = sbq.settings.read[min]
					end
					number = math.min(max, math.max(number, min))
					self:setText(tostring(number))
					sbq.widgetScripts[self.script](number, self.setting or self.id, self.groupName, self.groupKey)
				else
					sbq.playErrorSound()
				end
			elseif self.settingType == "table" then
				local success, parsed = pcall(sb.parseJson, self.text)
				if success and parsed then
					sbq.widgetScripts[self.script](parsed, self.setting or self.id, self.groupName, self.groupKey)
				else
					sbq.playErrorSound()
				end
			else
				sbq.widgetScripts[self.script](tostring(self.text),self.setting or self.id,self.groupName,self.groupKey)
			end
		end
	end
	self:setText(param.text)
end
function widgets.sbqTextBox:preferredSize() return {(self.explicitSize or {})[1] or 96, 14} end
function widgets.sbqTextBox:draw()
	theme.drawTextBox(self)
	if self.locked then
		local c = widget.bindCanvas(self.backingWidget)
		c:drawImage("/interface/scripted/sbq/lockedDisabled.png?multiply=FFFFFFBD", {6,7}, 1, nil, true )
	end
	widget.setPosition(self.subWidgets.content, vec2.add(widget.getPosition(self.backingWidget), {self.frameWidth, 0}))
	widget.setSize(self.subWidgets.content, vec2.add(widget.getSize(self.backingWidget), {self.frameWidth*-2, 0}))
	local c = widget.bindCanvas(self.subWidgets.content) c:clear()
	local color = self.focused and "#ffffff" or "#bfbfbf"
	if self.color then
	if type(self.color == "string") then -- hexcode or color name
		color = mg.getColor(self.color:gsub("#", ""))
		color = color and ("#" .. color)
	else color = self.color end -- assume rgb255 table
	end
	local vc = self.size[2]/2
	if self.focused then -- cursor
	local p = mg.measureString(self.text:sub(1, self.cursorPos))[1] - self.scrollPos
	c:drawRect({p, vc-4, p+0.5, vc+4}, '#' .. mg.getColor("accent"))
	elseif self.text == "" then
	c:drawText(self.caption, { position = {0, vc}, horizontalAnchor = "left", verticalAnchor = "mid" }, 8, "#7f7f7f")
	end
	c:drawText(self.text, { position = {-self.scrollPos, vc}, horizontalAnchor = "left", verticalAnchor = "mid" }, 8, color)
end

function widgets.sbqTextBox:isMouseInteractable() return not self.locked end
function widgets.sbqTextBox:onMouseButtonEvent(btn, down)
	if btn == 0 and down then
	if not self.focused then
		self:grabFocus()
		self:moveCursor(self.text:len())
	else -- find cursor position from mouse
		local tp = self:relativeMousePosition()[1] + self.scrollPos - self.frameWidth
		local fcp, len = 0, self.text:len()
		for i = 1, len do
		local m = mg.measureString(self.text:sub(1, i))[1]
		if m > tp then break end
		fcp = i
		end
		self:setCursorPosition(fcp)
	end
	return scrollMode[2] and self:captureMouse(btn)
	elseif not down and btn == self:mouseCaptureButton() then
	return self:releaseMouse()
	end
end
function widgets.sbqTextBox:onCaptureMouseMove(delta)
	if delta[1] ~= 0 then
	self:setScrollPosition(self.scrollPos - delta[1])
	end
end
function widgets.sbqTextBox:isWheelInteractable() return scrollMode[1] and self.textWidth > (self.size[1] - self.frameWidth*2) end
function widgets.sbqTextBox:onMouseWheelEvent(dir)
	self:setScrollPosition(self.scrollPos + dir*15)
end

function widgets.sbqTextBox:focus()
	if not self.focused and not self.locked then
	self:grabFocus()
	self:moveCursor(self.text:len())
	end
end
function widgets.sbqTextBox:blur() self:releaseFocus() end

function widgets.sbqTextBox:setText(t)
	if self.settingType == "number" then
		local value = tonumber(t)
		local color = "FFFFFF"
		local max = self.max
		local min = self.min
		if type(max) == "string" then
			max = sbq.settings.read[max]
		end
		if type(min) == "string" then
			min = sbq.settings.read[min]
		end
		if type(value) == "number" then
			if ((type(max) == "number") and (value == max))
				or ((type(min) == "number") and (value == min))
			then
				color = "FFFF00"
			elseif (type(max) == "number") and (type(min) == "number") then
				if (value > min) and (value < max) then
					color = "00FF00"
				end
			end
			if ((type(max) == "number") and (value > max))
				or ((type(min) == "number") and (value < min))
			then
				color = "FF0000"
			end
		else
			color = "FF0000"
		end
		self.color = color
	elseif self.settingType == "table" then
		if not t or (t == "") then
			t = "{}"
		end
		local success, parsed = pcall(sb.parseJson, t)
		if success and type(parsed) == "table" then
			self.color = "00FF00"
		else
			self.color = "FF0000"
		end
	end
	local c = self.text
	self.text = type(t) == "string" and t or ""
	if self.text ~= c then
	self.textWidth = mg.measureString(self.text)[1]
	self:queueRedraw()
	mg.startEvent(self.onTextChanged, self)
	end
end
function widgets.sbqTextBox:setColor(c)
	self.color = c
	self:queueRedraw()
end

function widgets.sbqTextBox:setScrollPosition(p)
	self.scrollPos = math.max(0, math.min(p, self.textWidth - (self.size[1] - self.frameWidth * 2) + 1))
	self:queueRedraw()
end
function widgets.sbqTextBox:setCursorPosition(p)
	local c = self.cursorPos
	self.cursorPos = util.clamp(p, 0, self.text:len())
	if self.cursorPos ~= c then
	self:queueRedraw()
	local cw = self.size[1] - self.frameWidth * 2 -- content width
	local cl = cw/2 - 3 -- content limit
	local p = mg.measureString(self.text:sub(1, self.cursorPos))[1] - cw/2
	self:setScrollPosition(util.clamp(self.scrollPos, p-cl, p+cl))
	end
end
function widgets.sbqTextBox:moveCursor(o) self:setCursorPosition(self.cursorPos + o) end

function widgets.sbqTextBox:onFocus() self.focused = true self:queueRedraw() end
function widgets.sbqTextBox:onUnfocus() self.focused = false self:queueRedraw() end
function widgets.sbqTextBox:onKeyEsc() mg.startEvent(self.onEscape, self) end
function widgets.sbqTextBox:acceptsKeyRepeat() return true end
function widgets.sbqTextBox:onKeyEvent(key, down, accel, rep)
	if down then
	if key == mg.keys.enter or key == mg.keys.kpEnter then
		self:releaseFocus()
		mg.startEvent(self.onEnter, self)
	elseif key == mg.keys.left then
		if accel.ctrl then
		local m = self.text:sub(1, self.cursorPos):match(ptLast)
		self:setCursorPosition(m and m:len() or 0)
		else
		self:moveCursor(-1)
		end
	elseif key == mg.keys.right then
		if accel.ctrl then
		local m = self.text:sub(self.cursorPos+1):match(ptNext)
		self:setCursorPosition(m and (self.text:len() - m:len()) or self.text:len())
		else
		self:moveCursor(1)
		end
	elseif key == mg.keys.home then self:setCursorPosition(0)
	elseif key == mg.keys["end"] then self:setCursorPosition(self.text:len())
	elseif key == mg.keys.del then
		if accel.alt then
		self:setText()
		elseif accel.ctrl then
		local m = self.text:sub(self.cursorPos+1):match(ptNext)
		self:setText(self.text:sub(1, self.cursorPos) .. (m or ""))
		else
		self:setText(self.text:sub(1, self.cursorPos) .. self.text:sub(self.cursorPos+2))
		end
	elseif key == mg.keys.backspace then
		if accel.alt then
		self:setText()
		elseif accel.ctrl then
		local m = self.text:sub(1, self.cursorPos):match(ptLast)
		self:setText(self.text:sub(1, m and m:len() or 0) .. self.text:sub(self.cursorPos+1))
		self:setCursorPosition(m and m:len() or 0)
		else
		self:setText(self.text:sub(1, math.max(0, self.cursorPos-1)) .. self.text:sub(self.cursorPos+1))
		self:moveCursor(-1)
		end
	else -- try as printable key
		local char = mg.keyToChar(key, accel)
		if char then
		self:setText(self.text:sub(1, self.cursorPos) .. char .. self.text:sub(self.cursorPos+1))
		self:moveCursor(1)
		end
	end
	--mg.setTitle("key: " .. key)
	end
end

-- events out
function widgets.sbqTextBox:onTextChanged() end
function widgets.sbqTextBox:onEnter() end
function widgets.sbqTextBox:onEscape() end


-- item grid ----------------------------------------------------------------------------------------------------------------------------------

widgets.sbqItemGrid = mg.proto(widgets.itemGrid, {
})

function widgets.sbqItemGrid:init(base, param)
	self.children = self.children or { } -- always have a children table

	self.columns = param.columns
	self.spacing = param.spacing
	if type(self.spacing) == "number" then self.spacing = {self.spacing, self.spacing} end
	self.autoInteract = param.autoInteract or param.auto
	self.containerSlot = param.containerSlot
	if self.containerSlot then self.autoInteract = "container" end

	self.directCache = param.directCache

	self.backingWidget = mkwidget(base, { type = "layout", layoutType = "basic", scissoring = false })

	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey

	if self.setting then
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
	end

	local slots = param.slots or 1
	if type(slots) == "table" then
		for _, slot in ipairs(slots) do
			self:addSlot(nil, slot)
		end
	else
		for i=1,slots do self:addSlot() end
	end
end

function widgets.sbqItemGrid:addSlot(item, params)
	local s = self:addChild (sb.jsonMerge({
		type = "sbqItemSlot",
		autoInteract = self.autoInteract,
		directCache = self.directCache,
		item = item,
	}, params or {}))
	if not self.autoInteract then
		s.onMouseButtonEvent = function(...) return self.onSlotMouseEvent(...) end
		s.onCaptureMouseMove = function(...) return self.onCaptureMouseMove(...) end
	end
	self:queueGeometryUpdate() -- new slots need positioned
end

function widgets.sbqItemGrid:updateGeometry()
	local container = self.autoInteract == "container"
	local slots = #(self.children)
	local cols = math.modf((self.size[1] + self.spacing[1]) / (18 + self.spacing[1]))
	local i = 1
	for j, s in pairs(self.children) do
		s.index = j -- shove this in for script use
		if container then s.containerSlot = (self.containerSlot or 1) + i - 1 end
		local row = math.modf((i-1) / cols)
		local col = i - 1 - (row * cols)
		s.position = { (18 + self.spacing[1]) * col, (18 + self.spacing[2]) * row }
		if s.visible then
			i = i + 1
		end
	end
	self:applyGeometry()
end

-- item slot ----------------------------------------------------------------------------------------------------------------------------------

widgets.sbqItemSlot = mg.proto(widgets.itemSlot, {
})

function widgets.sbqItemSlot:init(base, param)
	self.size = nil -- force recalculate
	self.hideRarity = param.hideRarity
	self.glyph = mg.path(param.glyph or param.colorGlyph)
	self.colorGlyph = not not param
	.colorGlyph                             -- some themes may want to render non-color glyphs as monochrome in their own colors
	self.color = param.color                -- might as well let themes have at this
	self.autoInteract = param.autoInteract or param.auto
	self.containerSlot = param.containerSlot
	if self.containerSlot then self.autoInteract = "container" end

	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey
	self.script = param.script
	self.acceptScript = param.acceptScript
	if self.setting then
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
	end

	if self.script then
		function self:onItemModified()
			if self.locked then return sbq.assignSettingValue(self.setting, self.groupName, self.groupKey) end
			sbq.widgetScripts[self.script](self:item() or {}, self.setting or self.id, self.groupName, self.groupKey)
		end
	end
	if self.acceptScript then
		function self:acceptsItem(item)
			if root.itemDescriptorsMatch(item, self.itemCache, true) then return true end
			if self.locked then return false end
			return sbq.widgetScripts[self.acceptScript](self, item)
		end
	end

	self.directCache = param.directCache
	--
	self.backingWidget = mkwidget(base, { type = "canvas" })
	self.subWidgets = {
		slot = mkwidget(base,
			{ type = "itemslot", callback = "_clickLeft", rightClickCallback = "_clickRight", showRarity = false, showCount = false }),
		count = mkwidget(base, { type = "label", mouseTransparent = true, hAnchor = "right" })
	}
	if param.item then self:setItem(param.item) end
	if self.autoInteract == "container" then -- start polling loop
		if not containerSlots then mg.startEvent(containerLoop) end
		table.insert(containerSlots, self)
	end
end

function widgets.sbqItemSlot:draw()

	widget.setText(self.subWidgets.count, self:prettyCount(self.storedCount))
	theme.drawItemSlot(self)
	local c = widget.bindCanvas(self.backingWidget)
	if self.locked then
		c:drawImage("/interface/scripted/sbq/lockedDisabled.png", {5,5}, 1, nil, true )
	end
end


-- button ----------------------------------------------------------------------------------------------------------------------------------

widgets.sbqButton = mg.proto(widgets.button, {
})

function widgets.sbqButton:init(base, param)
	widgets.button.init(self, base, param)
	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey
	self.value = param.value
	self.script = param.script

	if self.setting then
		sbq.settingIdentifiers[sbq.widgetSettingIdentifier(self)] = {self.setting, self.groupName, self.groupKey}
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
	end
	if self.script then
		function self:onClick()
			sbq.widgetScripts[self.script](self.value, self.setting or self.id, self.groupName, self.groupKey)
		end
	end
end

widgets.sbqIconButton = mg.proto(widgets.iconButton, {
})

function widgets.sbqIconButton:init(base, param)
	widgets.iconButton.init(self, base, param)
	self.setting = param.setting or self.parent.setting
	self.groupName = param.groupName or self.parent.groupName
	self.groupKey = param.groupKey or self.parent.groupKey
	self.value = param.value
	self.script = param.script

	if self.setting then
		sbq.settingIdentifiers[sbq.widgetSettingIdentifier(self)] = {self.setting, self.groupName, self.groupKey}
		sbq.settingWidgets[sbq.widgetSettingIdentifier(self)] = self
		if not self.id then self.id = sbq.widgetSettingIdentifier(self) end
	end
	if self.script then
		function self:onClick()
			sbq.widgetScripts[self.script](self.value, self.setting or self.id, self.groupName, self.groupKey)
		end
	end
end

-- the version of stardust from steam is out of date and this makes the width actually function
do -- label -------------------------------------------------------------------------------------------------------------------------------------
	widgets.label = mg.proto(mg.widgetBase, {
	  expandMode = {1, 0}, -- will expand horizontally, but not vertically
	  text = "",
	})

	function widgets.label:init(base, param)
	  self.text = mg.formatText(param.text)
	  self.color = param.color
	  self.fontSize = param.fontSize
	  self.align = param.align
	  self.wrap = not (param.wrap == false)
	  self.expandMode = param.expandMode


	  if param.inline then self.expandMode = {0, 0} end
	  if param.expand then self.expandMode = {2, 0} end
	  if param.width then
		self.width = param.width
		self.expandMode = {0, 0}
	  end

	  self.backingWidget = mkwidget(base, { type = "canvas" })
	end

	function widgets.label:preferredSize(width)
	  if self.explicitSize then return self.explicitSize end
	  local s = mg.measureString(self.text, self.wrap and width or nil, self.fontSize)
	  -- extra pixel to fit cut-off descenders in multiline text
	  if s[2] > math.ceil(self.fontSize or 8) then s[2] = s[2] + 1 end
	  if self.width then s[1] = self.width end
	  return s
	end

	function widgets.label:draw()
	  local c = widget.bindCanvas(self.backingWidget) c:clear()
	  local pos, ha = {0, self.size[2]}, "left"
	  if self.align == "center" or self.align == "mid" then
		pos[1], ha = self.size[1] / 2, "mid"
	  elseif self.align == "right" then
		pos[1], ha = self.size[1], "right"
	  end
	  local color = mg.getColor(self.color) or mg.getColor(theme.baseTextColor)
	  if color then color = '#' .. color end
	  c:drawText(self.text, { position = pos, horizontalAnchor = ha, verticalAnchor = "top", wrapWidth = self.wrap and self.size[1] + 1 or nil }, self.fontSize or 8, color)
	end

	function widgets.label:setText(t)
	  local old = self.text
	  self.text = mg.formatText(t)
	  if self.text ~= old then -- only do expensive parts if text actually changed
		self:queueRedraw()
		if self.parent then self.parent:queueGeometryUpdate() end
	  end
	end
end
do -- image -------------------------------------------------------------------------------------------------------------------------------------
widgets.image = mg.proto(mg.widgetBase, {
	file = "/assetmissing.png", -- fallback file
	imgSize = {0, 0},
	scale = 1
})

function widgets.image:init(base, param)
	self.size = nil -- force recalculate
	self.noAutoCrop = param.noAutoCrop
	self.file = mg.path(param.file)
	if self.noAutoCrop then
	self.imgSize = root.imageSize(self.file)
	else
	local r = root.nonEmptyRegion(self.file) or {0, 0, 0, 0}
	self.imgSize = rect.size(r)
	end
	self.scale = param.scale
	if type(self.scale) == "number" then self.scale = {self.scale, self.scale} end

	self.backingWidget = mkwidget(base, { type = "canvas" })
end
function widgets.image:preferredSize()
	if self.explicitSize then return self.explicitSize end
	return {math.ceil(self.imgSize[1] * self.scale[1]), math.ceil(self.imgSize[2] * self.scale[2])}
end
function widgets.image:draw()
	local c = widget.bindCanvas(self.backingWidget)
	c:clear()
	if self.noAutoCrop then
	c:drawImageDrawable(self.file, vec2.mul(c:size(), 0.5), self.scale)
	else
	c:drawImageRect(self.file, root.nonEmptyRegion(self.file) or {0, 0, 0, 0}, rect.withCenter(vec2.mul(self.size, 0.5), vec2.mul(self.imgSize, self.scale)))
	end
end
function widgets.image:setFile(f, noAutoCrop)
	self.file = mg.path(f)
	if noAutoCrop ~= nil then self.noAutoCrop = noAutoCrop end
	if self.noAutoCrop then
	self.imgSize = root.imageSize(self.file)
	else
	local r = root.nonEmptyRegion(self.file) or {0, 0, 0, 0}
	self.imgSize = rect.size(r)
	end
	if parent then parent:queueGeometryUpdate() end
end
function widgets.image:setScale(v)
	self.scale = v
	if parent then parent:queueGeometryUpdate() end
end
end


for id, t in pairs(widgets) do t.widgetType = id end
