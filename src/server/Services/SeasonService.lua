-- The season (design.md 5.8). Spring, summer, autumn and winter turn on the real calendar
-- (Clock.calendarDay, published by TimeService), so a visit finds the estate where the last one
-- left it.
--
-- Claims SeasonalFoliage (its Foliage attribute names the kind: Canopy, Orchard, Shrub, Flower,
-- Lawn) and SnowSurface. Each is dressed from Config.Season.Looks for the season, always
-- relative to how it was built in Studio, which is remembered the first time it is claimed, so
-- summer puts everything back exactly. The lighting follows through Season_ attributes that
-- AtmosphereService applies, and the season's name goes on ReplicatedStorage (EstateSeason) for
-- the pocket watch and the ambience.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attributes = require(Shared:WaitForChild("Attributes"))
local Bus = require(Shared:WaitForChild("Bus"))
local Clock = require(Shared:WaitForChild("Clock"))
local Config = require(Shared:WaitForChild("Config"))
local Tags = require(Shared:WaitForChild("Tags"))

local SeasonService = {}

local LOG = "[SeasonService]"
local settings = Config.Season
local TERRAIN_GRASS = { Enum.Material.Grass, Enum.Material.LeafyGrass }

local season -- the season now dressed
local built = {} -- [part] = { Color, Transparency, Material, CanCollide, CanQuery } as built
local terrainBuilt = {} -- [material] = Color3
local dressing = 0 -- bumped each time a re-dress starts, so a stale one stops

local function seasonFor(day)
	if settings.Fixed then
		return settings.Fixed
	end
	local index = math.floor((day + settings.DayOffset) / settings.RealDaysPerSeason) % #settings.Order
	return settings.Order[index + 1]
end

-- A colour times a tint, { r, g, b } with parts above 1 allowed.
local function multiply(color, tint)
	return Color3.new(math.min(color.R * tint[1], 1), math.min(color.G * tint[2], 1), math.min(color.B * tint[3], 1))
end

local function kindOf(part)
	if CollectionService:HasTag(part, Tags.SnowSurface) then
		return "Snow"
	end
	return part:GetAttribute(Attributes.Foliage)
end

local function remember(part)
	local original = built[part]
	if not original then
		original = {
			Color = part.Color,
			Transparency = part.Transparency,
			Material = part.Material,
			CanCollide = part.CanCollide,
			CanQuery = part.CanQuery,
		}
		built[part] = original
	end
	return original
end

local function dress(part, name)
	if not part:IsA("BasePart") then
		return
	end
	local original = remember(part)
	local looks = settings.Looks[name] or {}
	local look = looks[kindOf(part)] or {}
	if look.Color then
		part.Color = look.Color
	elseif look.Tint then
		part.Color = multiply(original.Color, look.Tint)
	else
		part.Color = original.Color
	end
	local material = look.Material and Enum.Material[look.Material]
	part.Material = material or original.Material
	local transparency = look.Transparency or original.Transparency
	part.Transparency = transparency
	local hidden = transparency >= 1 and original.Transparency < 1
	part.CanCollide = original.CanCollide and not hidden
	part.CanQuery = original.CanQuery and not hidden
end

local function dressTerrain(name)
	local terrain = Workspace.Terrain
	local look = (settings.Looks[name] or {}).Lawn or {}
	for _, material in ipairs(TERRAIN_GRASS) do
		if not terrainBuilt[material] then
			terrainBuilt[material] = terrain:GetMaterialColor(material)
		end
		local color = look.Color or (look.Tint and multiply(terrainBuilt[material], look.Tint))
		terrain:SetMaterialColor(material, color or terrainBuilt[material])
	end
end

local function claimed()
	local parts = CollectionService:GetTagged(Tags.SeasonalFoliage)
	for _, part in ipairs(CollectionService:GetTagged(Tags.SnowSurface)) do
		table.insert(parts, part)
	end
	return parts
end

-- Re-dresses everything a few hundred parts a frame, so a turn of the season never stalls.
local function dressAll(name)
	dressing = dressing + 1
	local token = dressing
	local parts = claimed()
	for index, part in ipairs(parts) do
		if token ~= dressing then
			return
		end
		if part.Parent then
			dress(part, name)
		end
		if index % settings.PartsPerStep == 0 then
			task.wait()
		end
	end
	dressTerrain(name)
	print(LOG, string.format("%s: %d planted and snow-bearing parts dressed", name, #parts))
end

-- Moves the Season_ lighting attributes to the season's values, over `seconds` (0 for at once).
local function light(name, seconds)
	local target = settings.Lighting[name] or {}
	local moves = {} -- { attribute, from, to }
	local function plan(prefix, values, neutral)
		local wanted = {}
		for field, value in pairs(values or {}) do
			wanted[prefix .. field] = value
		end
		for attribute, value in pairs(Lighting:GetAttributes()) do
			if string.sub(attribute, 1, #prefix) == prefix and wanted[attribute] == nil then
				local base = typeof(value) == "Color3" and Color3.new(1, 1, 1) or neutral
				table.insert(moves, { attribute, value, base, true })
			end
		end
		for attribute, value in pairs(wanted) do
			local from = Lighting:GetAttribute(attribute)
			if from == nil then
				from = typeof(value) == "Color3" and Color3.new(1, 1, 1) or neutral
			end
			table.insert(moves, { attribute, from, value, false })
		end
	end
	plan(Attributes.SeasonScalePrefix, target.Scale, 1)
	plan(Attributes.SeasonOffsetPrefix, target.Add, 0)

	local function set(alpha)
		for _, move in ipairs(moves) do
			local from, to = move[2], move[3]
			local value
			if type(from) == "number" then
				value = from + (to - from) * alpha
			else
				value = from:Lerp(to, alpha)
			end
			if alpha >= 1 and move[4] then
				value = nil -- back to neutral: remove it
			end
			Lighting:SetAttribute(move[1], value)
		end
	end
	if seconds <= 0 then
		set(1)
		return
	end
	task.spawn(function()
		local started = os.clock()
		while true do
			local alpha = math.min((os.clock() - started) / seconds, 1)
			set(alpha)
			if alpha >= 1 then
				return
			end
			task.wait(0.25)
		end
	end)
end

local function turnTo(name, gradual)
	local previous = season
	season = name
	ReplicatedStorage:SetAttribute(Attributes.Season, name)
	light(name, gradual and settings.TransitionSeconds or 0)
	task.spawn(dressAll, name)
	print(LOG, previous and string.format("the season turns: %s to %s", previous, name) or ("it is " .. name))
	Bus.publish(Bus.Topics.SeasonChanged, name)
end

function SeasonService.start()
	for _, tag in ipairs({ Tags.SeasonalFoliage, Tags.SnowSurface }) do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
			if season then
				dress(part, season)
			end
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
			built[part] = nil
		end)
	end
	if #claimed() == 0 then
		print(LOG, "waiting for instances tagged SeasonalFoliage or SnowSurface -- only the light will change")
	end
	task.spawn(function()
		local waiting = false
		while true do
			local day = Clock.calendarDay()
			if day then
				local name = seasonFor(day)
				if name ~= season then
					turnTo(name, season ~= nil)
				end
			elseif not waiting then
				waiting = true
				print(LOG, "waiting for TimeService to publish the calendar day")
			end
			task.wait(season and settings.CheckSeconds or 1)
		end
	end)
	print(LOG, string.format("started -- a season every %d days", settings.RealDaysPerSeason))
end

return SeasonService
