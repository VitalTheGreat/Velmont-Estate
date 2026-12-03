-- One-off, run in Studio's command bar (Edit mode), then save the place. Safe to run again.
--
-- Tags the grounds' planting for SeasonService (design.md 5.8). A Studio script may go by name;
-- the game's code never does, it reads only the tags and the Foliage attribute this leaves.
--  * SeasonalFoliage + Foliage = Canopy, Shrub or Flower, by the names the imported tree, bush
--    and flower models use;
--  * SeasonalFoliage + Foliage = Lawn on every other Grass or LeafyGrass part (the lawns and
--    banks, which take snow in winter);
--  * SnowSurface on roof-tile and shingle parts that face the sky.
-- Orchard (bare in winter, blossom in spring) is left for the owner: tag the orchard trees'
-- canopies SeasonalFoliage with Foliage = Orchard.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local FOLIAGE = "SeasonalFoliage"
local SNOW = "SnowSurface"

-- "Parent/Name" first, then the part's name alone.
local BY_PATH = {
	["MountainLaurelBush_Var01/Leaf"] = "Shrub", -- laurel keeps its leaves
	["Yellow flower/0 scale scene"] = "Flower",
}
local BY_NAME = {
	Leafs = "Canopy",
	Leaves = "Canopy",
	Leaf = "Canopy",
	LeafPart = "Canopy",
	TreeMeshTop = "Canopy",
	["TreeMesh Bottom"] = "Canopy",
	["Large Bush H"] = "Shrub",
	["Large Bush I"] = "Shrub",
	["small hedge"] = "Shrub",
	Hedge1 = "Shrub",
	bush = "Shrub",
	Bush = "Shrub",
	Plant = "Shrub",
	Ivy_B = "Shrub",
	["Urban Vines 2"] = "Shrub",
	["Dense Leaf patch"] = "Shrub",
	GrassPlants = "Shrub",
	Flower = "Flower",
	ZorRose = "Flower",
	["der flower"] = "Flower",
}
local BY_PARENT = {
	["Дерево"] = "Canopy", -- an imported tree whose meshes carry no part names
}
local LAWN_MATERIALS = { [Enum.Material.Grass] = true, [Enum.Material.LeafyGrass] = true }
local ROOF_MATERIALS = { [Enum.Material.RoofShingles] = true, [Enum.Material.ClayRoofTiles] = true }

local skip = Workspace:FindFirstChild("Household") -- waypoint markers, not planting

local counts = { Canopy = 0, Shrub = 0, Flower = 0, Lawn = 0, Snow = 0 }
for index, part in ipairs(Workspace:GetDescendants()) do
	if part:IsA("BasePart") and not (skip and part:IsDescendantOf(skip)) and part ~= Workspace.Terrain then
		local parentName = part.Parent and part.Parent.Name or ""
		local kind = BY_PATH[parentName .. "/" .. part.Name] or BY_NAME[part.Name] or BY_PARENT[parentName]
		if not kind and LAWN_MATERIALS[part.Material] then
			kind = "Lawn"
		end
		if kind then
			CollectionService:AddTag(part, FOLIAGE)
			part:SetAttribute("Foliage", kind)
			counts[kind] = counts[kind] + 1
		elseif ROOF_MATERIALS[part.Material] and part.CFrame.UpVector.Y > 0.3 then
			CollectionService:AddTag(part, SNOW)
			counts.Snow = counts.Snow + 1
		end
	end
	if index % 20000 == 0 then
		task.wait()
	end
end

print(
	string.format(
		"[SetupSeasons] tagged %d canopy, %d shrub, %d flower, %d lawn, %d snow-bearing",
		counts.Canopy,
		counts.Shrub,
		counts.Flower,
		counts.Lawn,
		counts.Snow
	)
)
