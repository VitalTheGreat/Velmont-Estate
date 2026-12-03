-- The post (design.md 5.8). Data only: PostService chooses a letter or two each estate morning and
-- lays them on the hall table; PostController draws the one being read.
--
-- A letter: Id (unique), From, Text (paragraphs, in order), an optional If and an optional Weight
-- (default 1; higher comes more often). If may name a Season ("Winter") and/or a Weather
-- ("Rain"), the weather in force when the post comes. Places and people here are the estate's
-- own; nothing beyond the gates is named.

local Letters = {}

Letters.All = {
	{
		Id = "PellOrchard",
		From = "T. Pell, the gardens",
		Text = {
			"The old pear by the wall has come through better than I feared. I have taken out the "
				.. "dead wood and it should give a fair crop if the frosts hold off.",
			"I would ask that nobody walks the beds by the long border until the new planting has "
				.. "taken. I have put string up, which I am told is not elegant.",
		},
		If = { Season = "Spring" },
	},
	{
		Id = "PellSummer",
		From = "T. Pell, the gardens",
		Text = {
			"The lawns want cutting twice a week in this weather, and I am only one man and a "
				.. "mower with opinions of its own.",
			"The roses by the terrace are at their best this week. If anyone means to sit out of "
				.. "an evening, now is the time.",
		},
		If = { Season = "Summer" },
	},
	{
		Id = "PellLeaves",
		From = "T. Pell, the gardens",
		Text = {
			"The leaves are down in the hedge walk faster than I can rake them. I have given up "
				.. "pretending otherwise until the last of them fall.",
			"I shall be lifting the tender plants into the glasshouse this week. Mind the barrows.",
		},
		If = { Season = "Autumn" },
	},
	{
		Id = "PellFrost",
		From = "T. Pell, the gardens",
		Text = {
			"Hard frost again last night. I have lagged the pipes to the stables and put sacking on "
				.. "the young box hedges.",
			"The drive is treacherous on the bend below the lodge before ten. Dunne has salted it, "
				.. "but I would take the car slowly.",
		},
		If = { Season = "Winter" },
	},
	{
		Id = "AgentAccounts",
		From = "The estate office",
		Text = {
			"The quarter's accounts are made up and await signature in the study. The roof over "
				.. "the east wing has been the principal expense, as expected.",
			"The slater advises that the north valley will want attention before another winter. "
				.. "I have asked for an estimate and will not act on it without your word.",
		},
		Weight = 2,
	},
	{
		Id = "WineMerchant",
		From = "Harcourt & Lisle, wine merchants",
		Text = {
			"Further to your standing order, a case of the claret and a half-case of the old tawny "
				.. "will come up with the carrier on Thursday.",
			"We hold a small parcel of a very good year in reserve, should the cellar want it. We "
				.. "would not offer it to everyone.",
		},
	},
	{
		Id = "Gunmaker",
		From = "Ferrand Bros., gunmakers",
		Text = {
			"The pair have been cleaned, the stocks re-oiled and the left barrel's ejector seen to. "
				.. "They will come back to you by the carrier this week.",
			"May we say that it is a pleasure to work on guns that are so evidently used and so "
				.. "evidently cared for.",
		},
	},
	{
		Id = "Invitation",
		From = "Lady Wrexley, Hollins Park",
		Text = {
			"We are having a few people for dinner on the twelfth and it would not be the same "
				.. "without you. Black tie, I am afraid; Hugh insists.",
			"Do say yes. The last time you refused, the conversation turned to drains and never " .. "recovered.",
		},
	},
	{
		Id = "ClayShoot",
		From = "The county clay shooting club",
		Text = {
			"The winter shoot will be held as usual on the last Saturday of the month. Entries close "
				.. "a week before.",
			"The committee notes that your score at the last meeting stands as the club's best for "
				.. "the season, and would be glad of the chance to see it beaten.",
		},
		If = { Season = "Winter" },
	},
	{
		Id = "RainGutters",
		From = "Mrs Hale",
		Text = {
			"The gutter over the back stairs is overflowing again in this rain and has made a "
				.. "pond of the area by the scullery door.",
			"I have put a pail under the worst of it. I mention it only so nobody is surprised by " .. "the pail.",
		},
		If = { Weather = "Rain" },
	},
	{
		Id = "Chimney",
		From = "J. Coombe, sweep",
		Text = {
			"I will be up on the fourteenth to do the drawing room and the library chimneys, as "
				.. "every autumn. The fires should be let out the night before.",
			"I would ask that the dog be kept in. He has views about brushes.",
		},
		If = { Season = "Autumn" },
	},
	{
		Id = "Postcard",
		From = "A postcard, no name",
		Text = {
			"Arrived safely. Weather vile, food excellent, company tolerable. Wish you were here, "
				.. "which is more than I can say for most people.",
		},
	},
	{
		Id = "Library",
		From = "Mallory's, booksellers",
		Text = {
			"The three volumes you asked after have turned up at a country sale, in their original "
				.. "boards and none the worse for a century in a damp house.",
			"We have put them aside. Shall we send them, or would you rather see them first?",
		},
	},
}

return Letters
