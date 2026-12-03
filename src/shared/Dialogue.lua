-- What the staff say (design.md 5.4). Data only: DialogueService serves it, the client draws it.
--
-- Each tree has an Opening list -- the first entry whose If holds names the node a conversation
-- starts at -- and Nodes. A node has Text (one string, or a list of strings: one is chosen at
-- random) and Options; an option's Next names the node it leads to, and no Next ends the
-- conversation. Options with an If are only offered when it holds.
--
-- Conditions (all optional, all must hold):
--   FirstMeeting = true/false  never spoken to this member of staff before
--   SpokenToday = true/false   already spoken to them on this estate day
--   Hours = { from, to }       estate hour, wrapping past midnight
--   Weather = "Rain"           the weather now in force
--   Rank = "Resident"          the player's rank is at least this
--   NotRank = "Resident"       the player's rank is below this
--
-- Text may carry {time} (the estate time, spoken: "a quarter past six") and {staff} (the
-- speaker's own name). Nobody is addressed as sir or madam: the house does not presume.

local Dialogue = {}

local LEAVE = { Text = "That will be all." }

Dialogue.Trees = {
	Butler = {
		Opening = {
			{ If = { FirstMeeting = true, Rank = "Owner" }, Node = "IntroduceOwner" },
			{ If = { FirstMeeting = true }, Node = "IntroduceGuest" },
			{ If = { Hours = { 5, 12 } }, Node = "Morning" },
			{ If = { Hours = { 12, 18 } }, Node = "Afternoon" },
			{ If = { Hours = { 18, 23 } }, Node = "Evening" },
			{ Node = "Late" },
		},
		Nodes = {
			IntroduceOwner = {
				Text = "Ashworth. I keep the door and the running of the house. Whatever is wanted, it is only a matter of asking.",
				Options = {
					{ Text = "Tell me about the house.", Next = "House" },
					{ Text = "Who else is on the staff?", Next = "Staff" },
					LEAVE,
				},
			},
			IntroduceGuest = {
				Text = "Welcome to Velmont. Ashworth -- I keep the door. Please make yourself at home.",
				Options = {
					{ Text = "Tell me about the house.", Next = "House" },
					LEAVE,
				},
			},
			Morning = {
				Text = {
					"Good morning. Breakfast has been laid since half past six.",
					"Good morning. It is {time}; the house is up and about.",
				},
				Options = {
					{ Text = "How is the weather?", Next = "Weather" },
					{ Text = "Who else is on the staff?", Next = "Staff" },
					LEAVE,
				},
			},
			Afternoon = {
				Text = {
					"Good afternoon. A quiet one so far.",
					"Good afternoon. It is {time}, if you are wondering.",
				},
				Options = {
					{ Text = "How is the weather?", Next = "Weather" },
					{ Text = "Is there anything to be done today?", Next = "Pastimes" },
					LEAVE,
				},
			},
			Evening = {
				Text = {
					"Good evening. Dinner is at half past seven.",
					"Good evening. There is a fire lit in the drawing room.",
				},
				Options = {
					{ Text = "How is the weather?", Next = "Weather" },
					{ Text = "Is there anything to be done tonight?", Next = "Pastimes" },
					LEAVE,
				},
			},
			Late = {
				Text = "It is {time}. I was about to see to the locks, unless something is needed.",
				Options = {
					{ Text = "Nothing more tonight, Ashworth.", Next = "GoodNight" },
				},
			},
			GoodNight = {
				Text = "Good night, then.",
				Options = {},
			},
			House = {
				Text = "Velmont was built to be lived in, not looked at. The hall, the drawing room and the "
					.. "study above it; the kitchens through the east wing. The map by the door shows the grounds.",
				Options = {
					{ Text = "And the grounds?", Next = "Grounds" },
					LEAVE,
				},
			},
			Grounds = {
				Text = "The lawn runs down to the gate, where Mr Dunne keeps the lodge. Mr Pell has the "
					.. "gardens. The clay range is below the house, if you shoot.",
				Options = {
					LEAVE,
				},
			},
			Staff = {
				Text = "Mrs Hale keeps the house, Mrs Briggs the kitchen. Mr Pell has the grounds and Mr Dunne the gate.",
				Options = {
					LEAVE,
				},
			},
			Weather = {
				Text = {
					"Fair, for now. I would not count on it past the afternoon.",
					"Grey, but holding.",
				},
				Variants = {
					{
						If = { Weather = "Rain" },
						Text = "Wet, I am afraid. There are umbrellas in the stand by the door.",
					},
					{ If = { Weather = "Fog" }, Text = "Thick fog off the low ground. It will burn off." },
					{ If = { Weather = "Overcast" }, Text = "Overcast. It may come to rain." },
				},
				Options = {
					LEAVE,
				},
			},
			Pastimes = {
				Text = "The car is ready in front of the house, and the range is set for a round of clays. "
					.. "The ledger in the study has your scores.",
				Options = {
					LEAVE,
				},
			},
		},
	},

	Housekeeper = {
		Opening = {
			{ If = { FirstMeeting = true }, Node = "Introduce" },
			{ If = { SpokenToday = true }, Node = "Again" },
			{ Node = "Greeting" },
		},
		Nodes = {
			Introduce = {
				Text = "Mrs Hale. I keep the house -- if anything is out of place, it is my doing or my business.",
				Options = {
					{ Text = "Which rooms do you see to?", Next = "Rounds" },
					LEAVE,
				},
			},
			Greeting = {
				Text = {
					"Mind the hall floor; it has just been done.",
					"Morning, noon or night, there is always a room wanting attention.",
				},
				Options = {
					{ Text = "Which rooms do you see to?", Next = "Rounds" },
					LEAVE,
				},
			},
			Again = {
				Text = "Back again? I have not moved a thing since.",
				Options = {
					LEAVE,
				},
			},
			Rounds = {
				Text = "The hall first thing, then the east wing and the pantry after luncheon, and the hall "
					.. "again before dinner. Dust does not keep hours.",
				Options = {
					LEAVE,
				},
			},
		},
	},

	Cook = {
		Opening = {
			{ If = { FirstMeeting = true }, Node = "Introduce" },
			{ If = { Hours = { 6.5, 8 } }, Node = "Busy" },
			{ If = { Hours = { 11.5, 13 } }, Node = "Busy" },
			{ If = { Hours = { 17.5, 19.5 } }, Node = "Busy" },
			{ Node = "Greeting" },
		},
		Nodes = {
			Introduce = {
				Text = "Mrs Briggs. The kitchen is mine, and so is anything that comes out of it.",
				Options = {
					{ Text = "What is for dinner?", Next = "Dinner" },
					LEAVE,
				},
			},
			Busy = {
				Text = "Not now -- there is a sauce on. Come back when it is served.",
				Options = {},
			},
			Greeting = {
				Text = {
					"You have caught me between meals. Sit, if you like.",
					"There is bread in the crock if you are peckish.",
				},
				Options = {
					{ Text = "What is for dinner?", Next = "Dinner" },
					LEAVE,
				},
			},
			Dinner = {
				Text = {
					"Lamb, with whatever Mr Pell has left me from the garden.",
					"A pie. Do not ask what is in it until you have eaten it.",
				},
				Options = {
					LEAVE,
				},
			},
		},
	},

	Groundskeeper = {
		Opening = {
			{ If = { FirstMeeting = true }, Node = "Introduce" },
			{ If = { Weather = "Rain" }, Node = "Rain" },
			{ Node = "Greeting" },
		},
		Nodes = {
			Introduce = {
				Text = "Pell. Gardens, lawns, gate at dusk. Anything that grows is my concern.",
				Options = {
					{ Text = "How are the gardens?", Next = "Gardens" },
					LEAVE,
				},
			},
			Greeting = {
				Text = {
					"Afternoon. Mind the beds.",
					"The lawn wants cutting again. It always does.",
				},
				Options = {
					{ Text = "How are the gardens?", Next = "Gardens" },
					LEAVE,
				},
			},
			Rain = {
				Text = "Good for the roses, bad for my knees.",
				Options = {
					LEAVE,
				},
			},
			Gardens = {
				Text = "The parterre is coming on. I shut the main gate at dusk, so if you go out in the "
					.. "car after that, Dunne will let you back in.",
				Options = {
					LEAVE,
				},
			},
		},
	},

	Gatekeeper = {
		Opening = {
			{ If = { FirstMeeting = true, Rank = "Owner" }, Node = "IntroduceOwner" },
			{ If = { FirstMeeting = true }, Node = "IntroduceGuest" },
			{ Node = "Greeting" },
		},
		Nodes = {
			IntroduceOwner = {
				Text = "Dunne, at the lodge. Nobody comes up the drive I have not seen first.",
				Options = {
					{ Text = "Who comes and goes?", Next = "Visitors" },
					LEAVE,
				},
			},
			IntroduceGuest = {
				Text = "Dunne. You will be expected at the house -- straight up the drive.",
				Options = {
					LEAVE,
				},
			},
			Greeting = {
				Text = {
					"All quiet on the drive.",
					"Nobody past the gate today but the post.",
				},
				Options = {
					{ Text = "Who comes and goes?", Next = "Visitors" },
					LEAVE,
				},
			},
			Visitors = {
				Text = "Whoever is on the list, and nobody who is not. That is the whole of the job.",
				Options = {
					LEAVE,
				},
			},
		},
	},
}

return Dialogue
