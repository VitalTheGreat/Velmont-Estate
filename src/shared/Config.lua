-- Shared configuration for Velmont Estate: every tunable number and asset ID lives here.
-- Lua 5.1-compatible Luau only.

local Config = {}

Config.PlaceName = "Velmont Estate"
Config.Version = "0.1.0"

-- Charcoal and champagne-gold palette, as Color3 values.
Config.Palette = {
	Charcoal = Color3.fromRGB(40, 42, 46),
	CharcoalDeep = Color3.fromRGB(26, 27, 30),
	Champagne = Color3.fromRGB(198, 170, 118),
	ChampagneSoft = Color3.fromRGB(224, 205, 168),
	Parchment = Color3.fromRGB(236, 231, 221),
}

-- Estate-wide tuning values.
Config.Estate = {
	EveningClockTime = 18.5,
	GateOpenSeconds = 2.5,
	MaxGuests = 24,
}

-- Net: how long a client waits for a server remote before warning that it is still waiting.
Config.Net = {
	ClientWaitWarnSeconds = 10,
}

-- Access (design.md 5.1). Private by default: anyone who is not Owner, Resident or Guest is
-- turned away at join unless OpenToVisitors is true.
Config.Access = {
	OpenToVisitors = false,
	-- Keyed by UserId: [123456789] = true
	ResidentUserIds = {},
	-- Stand-in for in-session invitations until OwnerService exists. Keyed by UserId.
	GuestUserIds = {},
	-- Studio test players who resolve to no rank (Player1, Player2 in a local server) get this
	-- instead of being turned away.
	StudioFallbackRank = "Owner",
	-- A group-owned place treats this group rank as the Owner.
	GroupOwnerRank = 255,
	ZonePollSeconds = 0.5,
	TurnedAwayMessage = "Velmont is not receiving visitors at present.",
}

-- Interaction: server-side re-validation of every ProximityPrompt.
Config.Interaction = {
	DistanceTolerance = 4, -- studs of slack for latency and character size
	CooldownSeconds = 0.3, -- per player, per prompt
}

-- Doors (DoorService). Per-door overrides are attributes on the tagged door; see Attributes.
Config.Doors = {
	OpenAngle = math.rad(95), -- swing about the door's pivot; set the pivot on the hinge in Studio
	SwingSeconds = 1.1,
	PromptDistance = 8,
	PromptHoldSeconds = 0,
	DefaultRequiredRank = "Visitor",
	ObjectText = "Door",
	OpenText = "Open",
	CloseText = "Close",
	LockedText = "Locked",
}

-- The estate clock (design.md 6.3). TimeService publishes an anchor; Clock.hours() reads it.
Config.Time = {
	StartHour = Config.Estate.EveningClockTime, -- dusk
	RealMinutesPerEstateDay = 60,
	HourLogCheckSeconds = 1,
}

-- Atmosphere (design.md 5.3). Keyframes by estate hour, blended once per UpdateSeconds.
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

Config.Atmosphere = {
	UpdateSeconds = 1,
	-- Created only when the place has none; anything placed in Studio is adopted instead.
	Bloom = { Size = 24, Threshold = 1.6 },
	SunRays = { Spread = 0.6 },
	DepthOfField = { FarIntensity = 0.08, NearIntensity = 0, FocusDistance = 60, InFocusRadius = 80 },
	Clouds = { Cover = 0.55, Density = 0.7 },
	Keyframes = {
		{
			hour = 0, -- night
			ambient = rgb(20, 22, 28),
			outdoorAmbient = rgb(42, 46, 60),
			brightness = 0.8,
			exposure = -0.2,
			envDiffuse = 0.35,
			envSpecular = 0.5,
			atmDensity = 0.4,
			atmHaze = 1.4,
			atmGlare = 0,
			atmColor = rgb(58, 64, 82),
			atmDecay = rgb(38, 42, 58),
			cloudColor = rgb(70, 74, 88),
			ccTint = rgb(220, 228, 255),
			ccSaturation = -0.15,
			ccContrast = 0.08,
			bloom = 0.45,
			sunRays = 0.01,
		},
		{
			hour = 5, -- before dawn
			ambient = rgb(30, 30, 38),
			outdoorAmbient = rgb(66, 66, 84),
			brightness = 1.1,
			exposure = -0.1,
			envDiffuse = 0.45,
			envSpecular = 0.6,
			atmDensity = 0.42,
			atmHaze = 2.4,
			atmGlare = 0.1,
			atmColor = rgb(104, 104, 126),
			atmDecay = rgb(64, 62, 84),
			cloudColor = rgb(120, 118, 134),
			ccTint = rgb(234, 234, 250),
			ccSaturation = -0.1,
			ccContrast = 0.06,
			bloom = 0.45,
			sunRays = 0.04,
		},
		{
			hour = 6.5, -- dawn
			ambient = rgb(60, 52, 50),
			outdoorAmbient = rgb(122, 106, 100),
			brightness = 2,
			exposure = 0,
			envDiffuse = 0.7,
			envSpecular = 0.8,
			atmDensity = 0.36,
			atmHaze = 2,
			atmGlare = 0.6,
			atmColor = rgb(205, 180, 160),
			atmDecay = rgb(120, 95, 90),
			cloudColor = rgb(236, 206, 190),
			ccTint = rgb(255, 240, 226),
			ccSaturation = -0.04,
			ccContrast = 0.06,
			bloom = 0.5,
			sunRays = 0.12,
		},
		{
			hour = 9, -- morning
			ambient = rgb(66, 66, 68),
			outdoorAmbient = rgb(124, 124, 128),
			brightness = 2.8,
			exposure = 0,
			envDiffuse = 1,
			envSpecular = 1,
			atmDensity = 0.3,
			atmHaze = 1.2,
			atmGlare = 0.3,
			atmColor = rgb(199, 202, 210),
			atmDecay = rgb(110, 112, 122),
			cloudColor = rgb(250, 250, 250),
			ccTint = rgb(255, 250, 244),
			ccSaturation = 0,
			ccContrast = 0.05,
			bloom = 0.35,
			sunRays = 0.06,
		},
		{
			hour = 13, -- midday
			ambient = rgb(70, 70, 72),
			outdoorAmbient = rgb(128, 128, 132),
			brightness = 3,
			exposure = -0.05,
			envDiffuse = 1,
			envSpecular = 1,
			atmDensity = 0.28,
			atmHaze = 1,
			atmGlare = 0.2,
			atmColor = rgb(199, 205, 214),
			atmDecay = rgb(106, 112, 125),
			cloudColor = rgb(255, 255, 255),
			ccTint = rgb(255, 252, 248),
			ccSaturation = 0,
			ccContrast = 0.05,
			bloom = 0.3,
			sunRays = 0.05,
		},
		{
			hour = 17, -- late afternoon
			ambient = rgb(68, 62, 58),
			outdoorAmbient = rgb(128, 116, 106),
			brightness = 2.6,
			exposure = 0,
			envDiffuse = 0.95,
			envSpecular = 1,
			atmDensity = 0.32,
			atmHaze = 1.6,
			atmGlare = 0.5,
			atmColor = rgb(214, 196, 172),
			atmDecay = rgb(118, 100, 88),
			cloudColor = rgb(250, 232, 210),
			ccTint = rgb(255, 244, 228),
			ccSaturation = 0.02,
			ccContrast = 0.07,
			bloom = 0.4,
			sunRays = 0.1,
		},
		{
			hour = 18.5, -- dusk
			ambient = rgb(58, 48, 44),
			outdoorAmbient = rgb(118, 98, 86),
			brightness = 2.2,
			exposure = 0.1,
			envDiffuse = 0.8,
			envSpecular = 0.9,
			atmDensity = 0.36,
			atmHaze = 2.2,
			atmGlare = 0.9,
			atmColor = rgb(214, 178, 140),
			atmDecay = rgb(120, 86, 70),
			cloudColor = rgb(232, 184, 150),
			ccTint = rgb(255, 234, 208),
			ccSaturation = 0.02,
			ccContrast = 0.08,
			bloom = 0.6,
			sunRays = 0.16,
		},
		{
			hour = 20, -- blue hour
			ambient = rgb(36, 36, 46),
			outdoorAmbient = rgb(70, 70, 92),
			brightness = 1.4,
			exposure = 0,
			envDiffuse = 0.55,
			envSpecular = 0.7,
			atmDensity = 0.38,
			atmHaze = 1.6,
			atmGlare = 0.2,
			atmColor = rgb(110, 110, 140),
			atmDecay = rgb(60, 58, 80),
			cloudColor = rgb(104, 104, 128),
			ccTint = rgb(232, 234, 255),
			ccSaturation = -0.08,
			ccContrast = 0.07,
			bloom = 0.5,
			sunRays = 0.04,
		},
		{
			hour = 22, -- night
			ambient = rgb(22, 24, 30),
			outdoorAmbient = rgb(44, 48, 62),
			brightness = 0.9,
			exposure = -0.15,
			envDiffuse = 0.38,
			envSpecular = 0.5,
			atmDensity = 0.4,
			atmHaze = 1.4,
			atmGlare = 0,
			atmColor = rgb(60, 66, 84),
			atmDecay = rgb(40, 44, 60),
			cloudColor = rgb(72, 76, 90),
			ccTint = rgb(222, 228, 255),
			ccSaturation = -0.14,
			ccContrast = 0.08,
			bloom = 0.45,
			sunRays = 0.01,
		},
	},
}

-- Head tracking (design.md 5.2, 6.4). Shared so sender, relay and receivers cannot disagree.
Config.HeadTracking = {
	SendHz = 20, -- client send tick
	RelayHz = 20, -- server relay tick
	RelayRadius = 150, -- studs; receivers further away get nothing
	ThresholdSteps = 2, -- quantised steps of change needed before a send
	-- Each axis quantises to 0..Steps over [-Range, Range]. Steps is even so neutral is exact.
	-- Packed value = yawStep * PackBase + pitchStep.
	Steps = 254,
	PackBase = 256,
	YawRange = math.rad(80),
	PitchRange = math.rad(55),
	MaxMessagesPerSecond = 30, -- server drop threshold per sender (SendHz plus slack)
	CullMargin = 50, -- receivers stop posing rigs beyond RelayRadius + this
}

-- Character posing (CharacterController). Shares sum to 1 so the head lands on the target; the
-- torso leaning into the look is the counter-lean.
Config.Character = {
	NeckYawShare = 0.65,
	WaistYawShare = 0.35,
	NeckPitchShare = 0.75,
	WaistPitchShare = 0.25,
	-- When the camera swings round to face the character, the head returns to centre.
	BehindFadeStart = math.rad(100),
	BehindFadeEnd = math.rad(140),
	LocalResponse = 18, -- smoothing rate, 1/s
	RemoteResponse = 9,
	BreathHz = 0.22,
	BreathPitch = math.rad(0.7),
	BreathLift = 0.012, -- studs
}

-- Camera (CameraController).
Config.Camera = {
	ShoulderOffset = Vector3.new(1.6, 0.35, 0),
	InteriorOffsetScale = 0.7,
	WallMargin = 0.75, -- studs kept between the focus and a wall
	ShoulderProbeHeight = 1.5, -- studs above the root the wall probe starts
	OutdoorMaxZoom = 20,
	InteriorMaxZoom = 9,
	VehicleMaxZoom = 26, -- seated in a car: no shoulder offset, room to see the car
	CeilingProbe = 16, -- studs above the head that count as a roof
	InteriorProbeSeconds = 0.25,
	FirstPersonDistance = 1, -- focus closer than this means first person
	DefaultFov = 70,
	MinFov = 55,
	MaxFov = 85,
	SwayIdle = math.rad(0.12),
	SwayWalk = math.rad(0.3),
	SwayRate = 0.35, -- noise speed
	SwayRollShare = 0.5,
	WalkSpeedReference = 16,
	Response = 6, -- easing rate for offset, zoom and FOV, 1/s
	AimResponse = 14, -- faster easing into and out of an aiming field of view (CameraEffects.aimFov)
	RecoilRecovery = 9, -- 1/s; how quickly a recoil kick (CameraEffects.kick) eases back out
	ZoomEpsilon = 0.01,
}

-- Footsteps (FootstepController). A surface with no sound IDs is silent and Roblox's default
-- footstep plays there instead. Audio must be licensed (design.md 8): Roblox's licensed
-- libraries or the owner's own uploads.
Config.Footsteps = {
	HearingDistance = 60, -- studs from the camera
	RollOffMinDistance = 6,
	MinSpeed = 1.5, -- studs/s before steps sound
	BaseStepsPerSecond = 1.6,
	StepsPerStud = 0.04, -- extra steps/s per stud/s of speed
	GroundProbe = 1.2, -- studs below the feet that still count as grounded
	PitchVariation = 0.06,
	VolumeVariation = 0.1,
	VoicesPerCharacter = 2,
	LandingPhase = 0.6, -- step phase after standing still, so the first step comes promptly
	CharacterWaitSeconds = 10,
	Surfaces = {
		Marble = { volume = 0.45, soundIds = {} }, -- TODO(sounds): hard soles on polished stone
		Gravel = { volume = 0.55, soundIds = {} }, -- TODO(sounds): loose gravel
		Hardwood = { volume = 0.5, soundIds = {} }, -- TODO(sounds): floorboards
		Carpet = { volume = 0.3, soundIds = {} }, -- TODO(sounds): muffled, carpet
		Grass = { volume = 0.4, soundIds = {} }, -- TODO(sounds): lawn
	},
	-- Floor material -> surface. A FootstepSurface attribute, or a MaterialVariant named after a
	-- surface, overrides this.
	MaterialSurfaces = {
		[Enum.Material.Marble] = "Marble",
		[Enum.Material.Granite] = "Marble",
		[Enum.Material.Slate] = "Marble",
		[Enum.Material.Limestone] = "Marble",
		[Enum.Material.Concrete] = "Marble",
		[Enum.Material.Pavement] = "Marble",
		[Enum.Material.Cobblestone] = "Marble",
		[Enum.Material.Brick] = "Marble",
		[Enum.Material.Basalt] = "Marble",
		[Enum.Material.Rock] = "Marble",
		[Enum.Material.Pebble] = "Gravel",
		[Enum.Material.Ground] = "Gravel",
		[Enum.Material.Sand] = "Gravel",
		[Enum.Material.Wood] = "Hardwood",
		[Enum.Material.WoodPlanks] = "Hardwood",
		[Enum.Material.Fabric] = "Carpet",
		[Enum.Material.Grass] = "Grass",
		[Enum.Material.LeafyGrass] = "Grass",
		[Enum.Material.Mud] = "Grass",
	},
}

-- Staff (design.md 5.4). One driver steps every NPC round-robin; NPCs far from every player move
-- along the graph without physics and keep their routines all the same.
Config.NPC = {
	MaxStaff = 8,
	StepHz = 10, -- per NPC
	ScheduleSeconds = 1, -- design.md 6.4: schedule evaluation at 1Hz
	WalkSpeed = 8, -- unhurried; a definition may override
	PhysicsRadius = 220, -- studs to the nearest player before an NPC is physically simulated
	ArriveRadius = 1.5, -- studs, flat distance that counts as reaching a route point
	StuckSeconds = 4, -- no progress for this long and the NPC steps over to its next point
	StuckProgress = 0.5,
	TurnSpeed = math.rad(220), -- radians/s when turning to face something
	SpawnRetrySeconds = 2,
	CharacterBuildRetrySeconds = 10,
	RespawnSeconds = 5,
	FellBelowMargin = 50, -- studs above FallenPartsDestroyHeight that counts as fallen
	FloorProbeUp = 1.5, -- studs above a route point the floor is searched from (one stair's rise)
	FloorProbeDepth = 4, -- studs below it
	FolderName = "EstateStaff",
	DisabledStates = {
		Enum.HumanoidStateType.Climbing,
		Enum.HumanoidStateType.Swimming,
		Enum.HumanoidStateType.Jumping,
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.Flying,
		Enum.HumanoidStateType.PlatformStanding,
	},
	-- Greet task
	GreetRadius = 16,
	GreetSeconds = 3,
	GreetCooldownSeconds = 300, -- real seconds before the same person is greeted again
	-- Tend task: a pause at each waypoint of the place, in real seconds
	TendPauseMin = 6,
	TendPauseMax = 14,
}

-- Weather (design.md 5.3). Each state lasts a random span of estate hours, then moves to one of
-- its Next states by Weight; Fog is only chosen, and only lasts, within its During windows.
-- Scale multiplies an Atmosphere keyframe field and Add is added after; fields not named stay
-- as the time of day has them. Rain (0 to 1) is how hard it rains, drawn on each client.
Config.Weather = {
	StepSeconds = 1, -- how often the server advances a change in progress
	TransitionHours = 0.75, -- estate hours to move from one weather to the next
	Start = "Clear",
	States = {
		Clear = {
			Weight = 5,
			Hours = { 3, 8 },
			Next = { "Clear", "Overcast", "Fog" },
		},
		Overcast = {
			Weight = 3,
			Hours = { 2, 5 },
			Next = { "Clear", "Overcast", "Rain", "Fog" },
			Scale = { brightness = 0.72, sunRays = 0.3, atmGlare = 0.3, envSpecular = 0.8, bloom = 0.8 },
			Add = { atmHaze = 0.8, cloudCover = 0.3, cloudDensity = 0.1, ccSaturation = -0.06 },
		},
		Rain = {
			Weight = 2,
			Hours = { 1, 3 },
			Next = { "Overcast" },
			Rain = 1,
			Scale = { brightness = 0.5, sunRays = 0, atmGlare = 0, envSpecular = 1.15, atmDensity = 1.35 },
			Add = { atmHaze = 1.6, cloudCover = 0.45, cloudDensity = 0.25, ccSaturation = -0.14, exposure = -0.15 },
		},
		Fog = {
			Weight = 2,
			Hours = { 1, 2.5 },
			Next = { "Clear", "Overcast" },
			During = { { 4.5, 8.5 }, { 17.5, 21 } }, -- dawn and dusk only
			Scale = { sunRays = 0.4, atmGlare = 0.2 },
			Add = { atmDensity = 0.35, atmHaze = 2.5, ccSaturation = -0.08 },
		},
	},
}

-- Rain as drawn on each client (WeatherController): a sheet of streaks over the camera that
-- stops under a roof. The texture is one of Roblox's built-in particle textures --
-- TODO(assets): a proper rain streak.
Config.Rain = {
	Rate = 2600, -- particles per second at full rain
	Area = 70, -- studs square over the camera
	Height = 40, -- studs above the camera they fall from
	Speed = 100,
	Lifetime = 0.6, -- long enough to fall past the camera, no longer
	Size = 0.3,
	Squash = 3, -- stretches each particle upright into a streak
	Color = Color3.fromRGB(190, 200, 215),
	Transparency = 0.2,
	LightInfluence = 0.6, -- a little of its own light, or it vanishes against grey sky
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	RoofCheckSeconds = 0.25,
	RoofHeight = 60, -- anything solid this far above the camera counts as a roof
}

-- Sound beds (AmbienceController). One bed plays at a time, crossfaded: a zone's own bed first
-- (Zones, by EstateData zone id), then the weather's (WeatherBeds), then the time of day. Every
-- SoundId is TODO(audio): licensed library sounds or the owner's own uploads; empty is silent.
Config.Ambience = {
	CheckSeconds = 0.5,
	CrossfadeSeconds = 4,
	MasterVolume = 1,
	RoofHeight = 60, -- anything solid this far over the camera means indoors
	NightFrom = 20.5,
	NightTo = 5.5,
	Beds = {
		OutdoorsDay = { SoundId = "", Volume = 0.4 }, -- birds, distant surf
		OutdoorsNight = { SoundId = "", Volume = 0.35 }, -- insects, owls
		OutdoorsWind = { SoundId = "", Volume = 0.4 }, -- overcast
		OutdoorsRain = { SoundId = "", Volume = 0.5 },
		OutdoorsFog = { SoundId = "", Volume = 0.25 }, -- muffled, sparse
		IndoorsDay = { SoundId = "", Volume = 0.15 }, -- room tone, a clock somewhere
		IndoorsNight = { SoundId = "", Volume = 0.12 },
		IndoorsRain = { SoundId = "", Volume = 0.35 }, -- rain on glass
		OutdoorsSpring = { SoundId = "", Volume = 0.45 }, -- birdsong
		OutdoorsWinter = { SoundId = "", Volume = 0.4 }, -- wind, bare branches
	},
	WeatherBeds = {
		Overcast = { Outdoors = "OutdoorsWind" },
		Rain = { Outdoors = "OutdoorsRain", Indoors = "IndoorsRain" },
		Fog = { Outdoors = "OutdoorsFog" },
	},
	Zones = {}, -- e.g. Stables = { Outdoors = "StableYard" } once that bed exists
	-- [season][bed] = the bed played instead of it in that season, when it has a SoundId.
	SeasonBeds = {
		Spring = { OutdoorsDay = "OutdoorsSpring" },
		Winter = { OutdoorsDay = "OutdoorsWinter", OutdoorsNight = "OutdoorsWinter" },
	},
}

-- Foot IK (FootIKController): feet set on stairs and slopes for characters near the camera.
Config.FootIK = {
	Range = 60, -- studs from the camera
	MaxCharacters = 6, -- nearest first; three rays each per frame
	ChooseSeconds = 0.5, -- how often the nearest are re-chosen
	FadeSpeed = 6, -- studs/s at which IK has faded out entirely; walking plays as animated
	BlendRate = 8, -- how quickly weight and hip height follow (per second)
	MaxDrop = 2, -- studs the hips may lower for a foot on a lower step
	ReachUp = 2.5, -- the rays start this far above the flat-ground floor (a higher step)
	ReachDown = 3, -- and reach this far below it (a lower step)
	MaxRest = 1, -- the most a resting foot's centre may sit above its ground
	SmoothTime = 0.05,
}

-- Seasons (SeasonService). The season turns every RealDaysPerSeason real days (Clock.calendarDay),
-- so it carries over from one visit to the next; set Fixed to a season's name to hold it there.
--
-- Looks[season][kind] dresses each SeasonalFoliage instance of that kind (its Foliage attribute)
-- and, under "Snow", each SnowSurface. Each field is optional; a kind a season leaves out wears
-- its own Studio look:
--   Tint          { r, g, b } multiplying the part's own colour, above 1 to warm or brighten
--                 (textured and SurfaceAppearance meshes ignore colour, so they show only
--                 Transparency and Material changes)
--   Color         replaces it
--   Transparency  1 hides the part and stops it colliding
--   Material      a Material name, e.g. "Snow"
-- "Lawn" also tints terrain grass.
Config.Season = {
	Order = { "Spring", "Summer", "Autumn", "Winter" },
	RealDaysPerSeason = 7, -- a four-week year
	DayOffset = 0, -- shifts which season today falls in
	Fixed = nil, -- e.g. "Winter"
	CheckSeconds = 30,
	PartsPerStep = 400, -- re-dressed per frame when the season turns
	TransitionSeconds = 20, -- the lighting's change when the season turns during a visit
	Looks = {
		Spring = {
			Canopy = { Tint = { 0.95, 1.08, 0.9 } },
			Orchard = { Tint = { 1.08, 1, 1.02 } }, -- blossom
			Shrub = { Tint = { 0.97, 1.05, 0.95 } },
			Lawn = { Tint = { 0.95, 1.08, 0.92 } },
		},
		Summer = {},
		Autumn = {
			Canopy = { Tint = { 1.35, 0.85, 0.45 } },
			Orchard = { Tint = { 1.3, 0.8, 0.45 } },
			Shrub = { Tint = { 1.08, 0.95, 0.78 } },
			Flower = { Tint = { 0.8, 0.7, 0.6 } },
			Lawn = { Tint = { 1.1, 0.97, 0.72 } },
		},
		Winter = {
			Canopy = { Tint = { 0.78, 0.76, 0.74 } },
			Orchard = { Transparency = 1 }, -- bare
			Shrub = { Tint = { 0.82, 0.86, 0.86 } },
			Flower = { Transparency = 1 },
			Lawn = { Material = "Snow", Color = Color3.fromRGB(232, 236, 240) },
			Snow = { Material = "Snow", Color = Color3.fromRGB(236, 239, 243) },
		},
	},
	-- Lighting modifiers (AtmosphereService), as for the weather: Scale multiplies a time-of-day
	-- field (a Color3 scale multiplies a colour), Add is added after.
	Lighting = {
		Spring = { Scale = { ccTint = Color3.new(0.98, 1, 0.97) }, Add = { ccSaturation = 0.04 } },
		Summer = { Scale = { brightness = 1.06 }, Add = { ccSaturation = 0.05 } },
		Autumn = { Scale = { ccTint = Color3.new(1, 0.95, 0.86) }, Add = { ccSaturation = -0.02 } },
		Winter = {
			Scale = { ccTint = Color3.new(0.92, 0.96, 1), brightness = 0.92 },
			Add = { ccSaturation = -0.12, atmHaze = 0.4 },
		},
	},
}

-- Fireplaces (HearthService lights them; HearthController draws them). Hours are estate hours.
Config.Hearth = {
	RequiredRank = "Guest",
	PromptDistance = 8,
	LightText = "Strike a match",
	LightHoldSeconds = 1.2, -- lighting a fire is a deliberate act, not a toggle
	LogText = "Add a log",
	LogHoldSeconds = 0.6,
	BurnHours = 3, -- a fresh fire
	LogHours = 1.5, -- each log added
	MaxHours = 6, -- the most a grate holds
	CheckSeconds = 2, -- the server's burn-out check
	-- Drawing (client): a fire's strength is its hours left over FullHours, at most 1; under
	-- EmberStrength only embers glow.
	FullHours = 3,
	EmberStrength = 0.15,
	Flame = {
		Size = 4,
		Heat = 7,
		Color = Color3.fromRGB(255, 140, 50),
		SecondaryColor = Color3.fromRGB(255, 60, 20),
	},
	Light = { Range = 18, Brightness = 2.4, Color = Color3.fromRGB(255, 150, 80), FlickerSpeed = 9 },
	Smoke = { Size = 5, Opacity = 0.22, RiseVelocity = 7, Color = Color3.fromRGB(170, 170, 175) },
	FlickerRange = 90, -- studs from the camera within which the light flickers every frame
	CrackleSoundId = "", -- TODO(audio): a licensed fire crackle, played at each lit hearth
	CrackleVolume = 0.5,
}

-- The post (PostService lays it; PostController reads it). Letters are in Letters.
Config.Post = {
	ArriveHour = 8, -- estate hour the morning post comes
	MinLetters = 1,
	MaxLetters = 2,
	RememberLetters = 6, -- a letter does not come again while it is among the last few laid
	CheckSeconds = 5,
	RequiredRank = "Guest",
	ObjectText = "The post",
	ActionText = "Read",
	PromptDistance = 8,
	PaperColor = Color3.fromRGB(236, 228, 210),
	LetterSize = Vector3.new(0.9, 0.03, 1.3),
	FanDegrees = 14,
	ReadWidth = 520, -- the client's page
	ReadDistance = 10, -- walking this far from where the letters were picked up puts them down
}

-- The gramophone (GramophoneService, GramophoneController). Records are in Records.
Config.Gramophone = {
	RequiredRank = "Guest",
	ObjectText = "The gramophone",
	ActionText = "Choose a record",
	PromptDistance = 8,
	ReachDistance = 12, -- choosing or lifting the needle from further than this is refused
	Volume = 0.6,
	RollOffMinDistance = 12,
	RollOffMaxDistance = 70,
	TurnsPerSecond = 1.3, -- 78 rpm
	CheckSeconds = 1, -- the server's end-of-record check
	BrowserWidth = 420,
}

-- The dog (design.md 5.8; CompanionService, CompanionController). Quiet by design: no markers,
-- no stats, no menu. He follows the owner, or whoever last called him; sits when you stop, lies
-- down when you stay, waits where a way is shut, and sleeps in front of a lit fire.
Config.Companion = {
	Name = "Bramble",
	FollowRank = "Owner", -- whom he follows of his own accord
	CallRank = "Guest", -- who may call him to heel
	CallKey = Enum.KeyCode.G,
	CallButton = Enum.KeyCode.ButtonL3,
	CallCooldownSeconds = 2,
	CallSoundId = "", -- TODO(audio): a short two-note whistle, licensed upload

	StepHz = 10, -- server steps (design.md 6.4)
	TrotSpeed = 9, -- studs a second
	RunSpeed = 16,
	RunBeyond = 30, -- studs behind his person before he runs
	HeelDistance = 5, -- he stops this close...
	FollowBeyond = 8, -- ...and sets off again past this
	StillTolerance = 1.5, -- studs his person may shift and still count as stopped
	SitSeconds = 3, -- his person stopped this long: he sits
	LieSeconds = 25, -- ...this long: he lies down
	SleepSeconds = 60, -- ...this long, with a fire lit within HearthRange: he sleeps in front of it
	HearthRange = 60,
	HearthSpot = 4.5, -- studs in front of the fire
	RepathSeconds = 1.5,
	StuckSeconds = 4, -- no way through for this long (a shut door): he sits and waits
	TurnRate = 5, -- radians a second

	-- How he is drawn (client). The mesh has no rig: he is posed whole.
	GaitHz = 2.6, -- strides a second at a trot (faster when running)
	GaitBob = 0.07,
	GaitPitch = 2.5, -- degrees
	SitPitch = 24, -- degrees nose-up, about his front feet
	LieDepth = 0.95, -- studs he settles into the floor lying down: his legs fold out of sight
	PoseSeconds = 0.5, -- to move between poses
	Smoothing = 12, -- how quickly he follows the server's position
}

-- Lights out (design.md 5.8): a behaviour of ScheduleService, carried out by LightingService.
-- Each room's lights go out at its hour, in this order, as the butler walks the house; every room
-- is lit again at MorningHour. Rooms are the Room attribute on EstateLight parts.
Config.LightsOut = {
	MorningHour = 6.5,
	Rooms = {
		{ Room = "Cellar", OutAt = 22 },
		{ Room = "EastWing", OutAt = 22.4 },
		{ Room = "Centre", OutAt = 22.7 },
		{ Room = "WestWing", OutAt = 23 },
		{ Room = "EntranceHall", OutAt = 23.3 }, -- the butler's last stop before he retires
		{ Room = "Upstairs", OutAt = 23.75 },
	},
	StaggerSeconds = 0.12, -- between one lamp and the next in a room, so it goes dark lamp by lamp
}

-- The guest book (GuestBookService; SaveService keeps it once saving is approved).
Config.GuestBook = {
	RequiredRank = "Visitor", -- everyone who visits signs
	PromptDistance = 8,
	ObjectText = "The guest book",
	SignText = "Sign",
	SignHoldSeconds = 0.8,
	ReadText = "Read",
	ReadKey = Enum.KeyCode.F,
	Keep = 500, -- signatures kept in the book
	ShowLines = 14, -- the newest shown when it is read
	ReadWidth = 460,
	ReadDistance = 10,
}

-- Conversations with the staff (DialogueService, DialogueController). Lines are in Dialogue.
Config.Dialogue = {
	ActionText = "Speak",
	PromptDistance = 8,
	CloseDistance = 14, -- walking further than this from them ends it
	IdleSeconds = 90, -- a conversation left this long ends
	CheckSeconds = 0.5,
	GreetSeconds = 1.2, -- the staff member's nod before they settle to listen
	Width = 560, -- the client's panel
}

-- Saving player records (SaveService). OFF until the owner approves: while Enabled is false no
-- DataStore is read or written and records last for the visit only.
Config.Save = {
	Enabled = false,
	StoreName = "VelmontRecords",
	KeyPrefix = "player_",
	AutosaveSeconds = 120, -- also refreshes the session lock; keep well under LockStaleSeconds
	LockStaleSeconds = 600, -- a lock this old is an abandoned server's
	Retries = 4,
	BackoffSeconds = 1, -- doubled after each failed try
	CloseWaitSeconds = 25, -- how long shutdown waits for the last saves
}

-- Waypoint graph (PathingService and NavGraph).
Config.Pathing = {
	LinkRadius = 60, -- waypoints within this distance and in clear sight of each other are linked
	LinkProbeHeight = 3, -- studs above the floor the sight line runs at
	StartCandidates = 8, -- nearest waypoints tried when joining the graph
	RebuildYieldEvery = 200, -- sight tests between yields while the graph rebuilds
	ReportDelaySeconds = 1, -- quiet time after waypoints change before the graph is rebuilt and logged
	OffGraphAgent = { AgentRadius = 2, AgentHeight = 5.5, AgentCanJump = false },
}

-- Staff appearance, keyed by NPCDefinitions Appearance (or Id). Description fields are
-- HumanoidDescription properties; asset IDs left at 0 are TODO(assets): pick licensed clothing.
Config.StaffAppearance = {
	Butler = {
		SkinColor = Color3.fromRGB(234, 198, 168),
		Description = { Shirt = 0, Pants = 0, HeightScale = 1.02, WidthScale = 0.95 },
	},
	Groundskeeper = {
		SkinColor = Color3.fromRGB(204, 152, 118),
		Description = { Shirt = 0, Pants = 0, HeightScale = 0.98, WidthScale = 1.02 },
	},
	Housekeeper = {
		SkinColor = Color3.fromRGB(240, 210, 186),
		Description = { Shirt = 0, Pants = 0, HeightScale = 0.96, WidthScale = 0.92 },
	},
	Cook = {
		SkinColor = Color3.fromRGB(226, 182, 150),
		Description = { Shirt = 0, Pants = 0, HeightScale = 0.94, WidthScale = 1.05 },
	},
	Gatekeeper = {
		SkinColor = Color3.fromRGB(196, 146, 112),
		Description = { Shirt = 0, Pants = 0, HeightScale = 1, WidthScale = 1 },
	},
}

-- Staff animations (NPCAnimator), one per StaffState. The default R15 idle, walk and wave are
-- Roblox's own and usable anywhere. An empty Id falls back to idle -- TODO(animations).
Config.StaffAnimations = {
	FadeSeconds = 0.3,
	WalkReferenceSpeed = 16, -- the walk animation's natural speed in studs/s
	CharacterWaitSeconds = 10,
	States = {
		Idle = { Id = "rbxassetid://507766388", Priority = "Idle", Looped = true },
		Walk = { Id = "rbxassetid://507777826", Priority = "Movement", Looped = true },
		Greet = { Id = "rbxassetid://507770239", Priority = "Action", Looped = false },
		Tend = { Id = "", Priority = "Action", Looped = true }, -- TODO(animations): kneeling, weeding
		Mow = { Id = "", Priority = "Action", Looped = true }, -- TODO(animations): pushing a mower
		Dust = { Id = "", Priority = "Action", Looped = true }, -- TODO(animations): dusting
		Sweep = { Id = "", Priority = "Action", Looped = true }, -- TODO(animations): sweeping
		Cook = { Id = "", Priority = "Action", Looped = true }, -- TODO(animations): at the range, stirring
	},
}

-- Vehicles (VehicleService). Per-car physics lives in VehicleDefinitions.
Config.Vehicles = {
	FolderName = "EstateVehicles",
	ParkTorque = 40000, -- wheel brake holding an unattended car
	SpawnClearance = 0.5, -- studs between the pad and the lowest point of the car
	SpringLength = 3, -- studs from a wheel's centre up to its spring's top mount
	WheelClearanceRadii = 2.5, -- body parts within this many wheel radii of a wheel never collide with it
	CheckSeconds = 1, -- how often live cars are checked (fallen, too fast)
	FellBelowMargin = 50,
	-- A driver's car faster than its TopSpeed times this, for SpeedGraceSeconds, is taken back.
	SpeedTolerance = 1.6,
	SpeedGraceSeconds = 2,
}

-- Garage pads (GarageService).
Config.Garage = {
	PromptDistance = 12,
	PromptHoldSeconds = 0.5,
	ActionText = "Have it brought round",
	ParkedRadius = 6, -- studs from its pad within which a car counts as parked
	RefreshSeconds = 1,
}

-- Driving feel (ChassisController, driver's client only).
Config.Chassis = {
	StopSpeed = 1.5, -- studs/s below which the car counts as stopped (gear changes, hold brake)
	CoastTorque = 600, -- rolling resistance with no throttle
	SteerRate = 3, -- per second, how fast the wheel follows the input
	SteerSpeedFalloff = 0.6, -- share of steering lock lost at top speed
	MotorSign = -1, -- wheel spin direction for forward travel, given how VehicleService builds axles
	SteerSign = 1,
}

-- The clay range (SkeetService). A round is 25 clays over five stands: Sequence lists, per stand,
-- each presentation in order as the trap houses it throws from -- one house is a single, two are a
-- double. Adding a stand is a row here plus a ShootingStand part.
Config.Range = {
	RequiredRank = "Guest",
	KeepRounds = 50, -- rounds kept in each player's record; the oldest go first
	PlaqueCheckDelay = 8, -- seconds after joining before a stored best is read for the plaque
	Sequence = {
		{ { "High" }, { "Low" }, { "High", "Low" }, { "High" } },
		{ { "High" }, { "Low" }, { "High", "Low" }, { "Low" } },
		{ { "High" }, { "Low" }, { "High", "Low" }, { "High" } },
		{ { "High" }, { "Low" }, { "High", "Low" }, { "Low" } },
		{ { "High" }, { "Low" }, { "High", "Low" }, { "High" } },
	},
	StandRadius = 6, -- studs (flat) from a stand's centre within which its shooter may call and fire
	StandHeight = 8, -- studs above or below the stand still counted as on it
	PullDelayMin = 0.15, -- seconds between the call and the release, chosen at random
	PullDelayMax = 0.8,
	PresentationTimeoutSeconds = 10, -- a presentation whose clays never resolve is void and thrown again
	AbandonDistance = 120, -- studs from the stand; further than this for AbandonSeconds ends the round
	AbandonSeconds = 20,
	PromptDistance = 10,
	PromptHoldSeconds = 0.4,
	BeginText = "Shoot a round",
	StopText = "Stop the round",
	PostObjectText = "Clay range",
	BoardPixelsPerStud = 60,
	Sounds = { Launch = "" }, -- trap throwing; licensed audio only (design.md 8)
}

-- Clay flight (DiscService, ClayController, ShotgunService share ClayFlight). The clay's own
-- gravity and a linear drag replace Workspace gravity so a throw carries like a real one at
-- estate scale; per-house speed and elevation are in Houses (overridable on the TrapHouse part).
Config.Clay = {
	Gravity = 20, -- studs/s^2
	Drag = 0.2, -- 1/s; speed lost in proportion to speed
	Houses = {
		High = { Speed = 85, Elevation = 10 },
		Low = { Speed = 85, Elevation = 16 },
	},
	JitterDegrees = 1.5, -- random spread of each throw, yaw and pitch
	Diameter = 0.9,
	Thickness = 0.14,
	Color = Color3.fromRGB(222, 96, 38),
	SpinRate = 18, -- radians/s, cosmetic
	MaxFlightSeconds = 8,
	CheckHz = 20, -- server landing checks
	BrokenLingerSeconds = 1, -- the server keeps a broken clay this long so clients can show the break
	LandedLingerSeconds = 6,
	FolderName = "EstateClays",
	Fragments = 6,
	FragmentSize = 0.28,
	FragmentSpeed = 14,
	FragmentLifeSeconds = 2.5,
	DustCount = 24,
}

-- The shotgun (ShotgunService resolves, ShotgunController handles input and feel). A break-action
-- over-under: two shells, reloaded by breaking it. Hits are resolved on the server against where
-- each clay was when the shot reached it, so leading the clay matters exactly as it does outdoors.
Config.Shotgun = {
	Shells = 2,
	ReloadSeconds = 1.4,
	MinFireInterval = 0.15,
	ShotSpeed = 1100, -- studs/s; shot reaches a clay 80 studs out in about 0.07s
	InnerConeDegrees = 1.6, -- half-angle of the pattern's dense core: every clay inside breaks
	OuterConeDegrees = 3.2, -- half-angle of the pattern's edge: breaking chance falls to nothing here
	MaxRange = 150, -- studs; past this the pattern is too thin to break a clay
	MaxOriginOffset = 30, -- studs a shot's claimed origin (the camera) may be from the shooter's head
	PingShare = 0.5, -- of Player:GetNetworkPing() rewound when resolving a shot
	MaxRewindSeconds = 0.35,
	AimFov = 48,
	RecoilPitch = math.rad(3.2),
	RecoilYaw = math.rad(0.6),
	LeadIndicator = false, -- a mark where the shot must go; off, as on a real range
	Keys = {
		Fire = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2 },
		Aim = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2 },
		Reload = { Enum.KeyCode.R, Enum.KeyCode.ButtonY },
		Pull = { Enum.KeyCode.F, Enum.KeyCode.ButtonX },
	},
	PullCall = "Pull!",
	BeadSize = 5, -- pixels; the bead at the centre of view while shooting
	ShellEjectSpeed = 9,
	Sounds = { Fire = "", Reload = "", Empty = "" }, -- licensed audio only (design.md 8)
	HearingDistance = 400,
}

-- The diegetic interface (design.md 5.7): no HUD. Time from a pocket watch, the grounds from a map
-- in the hall, settings and records from a ledger on the study desk. Screen-space panels, where
-- unavoidable, use UITheme only.
Config.Interface = {
	-- Roblox's own screen furniture, hidden. Chat stays.
	HiddenCoreGui = {
		Enum.CoreGuiType.Health,
		Enum.CoreGuiType.Backpack,
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.EmotesMenu,
	},
	Prompt = {
		Width = 250, -- pixels
		Height = 54,
		HoldBar = 2,
	},
	Watch = {
		Keys = { Enum.KeyCode.T, Enum.KeyCode.DPadUp },
		Size = 270, -- pixels at a 1080-pixel-high screen; scales with the screen
		RaiseSeconds = 0.45,
		Numerals = { "XII", "III", "VI", "IX" },
		DayNames = { "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" },
	},
	Map = {
		-- The part of the grounds the map shows: centre (X, Z) and width in studs; the height
		-- follows the map part's proportions.
		Center = Vector2.new(520, 250),
		Span = 1500,
		CellsAcross = 60, -- survey resolution; each cell is one raycast, made once per client
		PixelsPerStud = 50,
		ActiveDistance = 18, -- staff marks show and move while you stand this close
		UpdateSeconds = 0.25,
		Labels = {
			{ Text = "Velmont", Position = Vector3.new(518, 0, 430) },
			{ Text = "Front Drive", Position = Vector3.new(518, 0, 250) },
			{ Text = "Clay Range", Position = Vector3.new(560, 0, 690) },
			{ Text = "Lawn", Position = Vector3.new(560, 0, -150) },
		},
	},
	Ledger = {
		ObjectText = "The ledger",
		ActionText = "Open",
		PromptDistance = 7,
		CloseDistance = 14, -- walking further than this from the desk closes it
		Width = 640,
		Height = 460,
	},
}

-- Personal settings, kept on the player's own client and set in the ledger (LedgerController).
-- Each lists its choices in order; the ledger shows them as they appear here.
Config.Settings = {
	{
		Id = "CameraSway",
		Label = "Camera sway",
		Default = true,
		Options = { { Label = "On", Value = true }, { Label = "Off", Value = false } },
	},
	{
		Id = "FieldOfView",
		Label = "Field of view",
		Default = 70,
		Options = {
			{ Label = "Narrow", Value = 60 },
			{ Label = "Natural", Value = 70 },
			{ Label = "Wide", Value = 80 },
		},
	},
	{
		Id = "FootstepVolume",
		Label = "Footsteps",
		Default = 1,
		Options = { { Label = "Full", Value = 1 }, { Label = "Soft", Value = 0.5 }, { Label = "Off", Value = 0 } },
	},
}

return Config
