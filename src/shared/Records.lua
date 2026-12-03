-- The record collection (design.md 5.8). Data only: GramophoneService plays them, the client
-- browses the sleeves. SoundId is left empty until the owner supplies a licensed upload
-- (TODO(audio)); a record without one can be looked at but not played.
--
-- Id (unique), Title, Artist, Year, Sleeve (the sleeve's colour), SoundId.

local Records = {}

Records.All = {
	{
		Id = "Nocturnes",
		Title = "Nocturnes",
		Artist = "Chopin, for solo piano",
		Year = 1932,
		Sleeve = Color3.fromRGB(46, 58, 82),
		SoundId = "",
	},
	{
		Id = "Goldberg",
		Title = "The Goldberg Variations",
		Artist = "Bach, for harpsichord",
		Year = 1933,
		Sleeve = Color3.fromRGB(112, 84, 44),
		SoundId = "",
	},
	{
		Id = "Gymnopedies",
		Title = "Gymnopédies",
		Artist = "Satie, for solo piano",
		Year = 1930,
		Sleeve = Color3.fromRGB(180, 170, 150),
		SoundId = "",
	},
	{
		Id = "SalonOrchestra",
		Title = "Waltzes for an Evening",
		Artist = "A salon orchestra",
		Year = 1928,
		Sleeve = Color3.fromRGB(120, 36, 40),
		SoundId = "",
	},
	{
		Id = "StringQuartet",
		Title = "String Quartet in D",
		Artist = "Haydn, the 'Lark'",
		Year = 1935,
		Sleeve = Color3.fromRGB(64, 88, 60),
		SoundId = "",
	},
	{
		Id = "DanceBand",
		Title = "After Midnight",
		Artist = "A dance band",
		Year = 1934,
		Sleeve = Color3.fromRGB(24, 24, 28),
		SoundId = "",
	},
}

function Records.find(id)
	for _, record in ipairs(Records.All) do
		if record.Id == id then
			return record
		end
	end
	return nil
end

return Records
