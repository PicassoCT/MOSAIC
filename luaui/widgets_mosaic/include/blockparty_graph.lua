-- Here to Stay | MOSAIC | Borderline-Techno
-- Eight 4/4 bars per file. Lines come in pairs, one pair every two bars.
local Graph = {bpm = 126, bars = 8, beatsPerBar = 4}
Graph.seconds = Graph.bars * Graph.beatsPerBar * 60 / Graph.bpm
Graph.sections = {
    hub = {title = "Here to Stay", family = "hub",
        to = {},
        lines = {
            "Hey! Hey! (Here to stay!)", "We are here to stay!",
            "Long after the last of us", "Has gone away,",
            "One of us will dance and sway,", "Singing every step of the way!",
            "Hey! Hey! (Here to stay!)", "WE ARE HERE TO STAY!",
        },
    },
    hub2 = {title = "Who's Singing?", family = "hub",
        to = {},
        lines = {
            "When the last of us is gone,", "Who's that singing? (WE ARE!)",
            "Who's that dancing in the dawn?", "Who's still swinging? (WE ARE!)",
            "Past the port and round the bay,", "Hear us from a mile away!",
            "Hey! Hey! (Here to stay!)", "WE ARE HERE TO STAY!",
        },
    },
    joy1 = {title = "Sweet Water", family = "joy",
        to = {"sad2", "joy2", "rage2"},
        lines = {
            "Sunshine! (Sweet water!)", "Hot day! (Night hotter!)",
            "Last mango! (Cut it in two!)", "Who gets the big half? (YOU! YOU! YOU!)",
            "Juice on my chin, that wicked grin,", "Little wins and little sins!",
            "Open up! (Let who in?)", "Let the good, good trouble in!",
        },
    },
    joy2 = {title = "Little Wins", family = "joy",
        to = {"joy3", "rage1", "sad1"},
        lines = {
            "Clean sheets! (Cool breeze!)", "Your bare feet between my knees!",
            "Fresh bread! (Real butter!)", "One kiss! (Another!)",
            "Good news! (Bad weather!)", "Two old fools still together!",
            "Little wins! (Little sins!)", "Round and round the whole block spins!",
        },
    },
    joy3 = {title = "One More Song", family = "joy",
        to = {"rage2", "sad1", "joy1"},
        lines = {
            "One more song, then we go!", "(You said that an hour ago!)",
            "One more song, then we go!", "(You said that an hour ago!)",
            "Here comes the sun! (Another one!)", "Here comes the sun! (Another one!)",
            "One more song! (One more song!)", "We've been good for far too long!",
        },
    },
    sad1 = {title = "Nana's Tune", family = "sad",
        to = {"joy3", "sad2", "rage3"},
        lines = {
            "Summer rain on the windowpane,", "Nana, how'd it go again?",
            "(Na-na-na… na-na-na…)", "(Na-na-na… na-na-na…)",
            "Lost the words at seventeen.", "Still know where you used to breathe.",
            "Na-na-na…", "(Na-na-na…)",
        },
    },
    sad2 = {title = "The Bigger Half", family = "sad",
        to = {"joy1", "sad3", "rage1"},
        lines = {
            "Half for me… (Half for you…)", "Half the sky, half the moon.",
            "Every summer, right on cue,", "I still cut the mango in two.",
            "Who gets the big half?", "(You… you… you…)",
            "I leave it on the plate for you.", "(You… you… you…)",
        },
    },
    sad3 = {title = "Red on the Bay", family = "sad",
        to = {"rage3", "joy1", "sad1"},
        lines = {
            "Red on the water…", "Red on the bay…",
            "Tell me it's sunset.", "(It's sunset.) Okay…",
            "Hold me a little.", "Don't look that way.",
            "Call it a beautiful day.", "(Let it play… let it play…)",
        },
    },
    rage1 = {title = "Rent Is Due", family = "rage",
        to = {"rage2", "joy2", "sad2"},
        lines = {
            "Paid for the floor! (Paid for the wall!)", "Who's got the key? (Nobody at all!)",
            "Paid for the sun! (Paid for the view!)", "First of the month! (Rent is due!)",
            "Landlord sleeping twenty floors up!", "Turn it up! (TURN IT UP!)",
            "If he owns the whole damn block,", "Let him feel the building rock!",
        },
    },
    rage2 = {title = "Kill the Meter", family = "rage",
        to = {"joy3", "rage3", "sad1"},
        lines = {
            "I trained the box! (Click, click!)", "It took my job! (Quick, quick!)",
            "Now it bills me when I breathe!", "Take the meter! (Leave the beat!)",
            "Kill the power! (We've got feet!)", "Two bare heels on hot concrete!",
            "Clap it out on every street!", "TAKE THE METER! LEAVE THE BEAT!",
        },
    },
    rage3 = {title = "Look Up", family = "rage",
        to = {"sad3", "joy3", "rage1"},
        lines = {
            "Hey, little eye in the sky!", "Count us once as you go by!",
            "Count us twice! (You missed a few!)", "Now the whole block's waving at you!",
            "Fuck da war! (Fuck da drone!)", "Send that little bastard home!",
            "Whose street? (OUR STREET!)", "WHO'S STILL HERE? (WE ARE!)",
        },
    },
}
local spokes = {"joy1", "joy2", "joy3", "sad1", "sad2", "sad3", "rage1", "rage2", "rage3"}

Graph.spokeFamilies = {}
for _, sectionID in ipairs(spokes) do
    Graph.spokeFamilies[Graph.sections[sectionID].family] = true
end

-- Local to the listener. No synced state or changes to math.randomseed.
local Router = {}
Router.__index = Router
local function choose(self, pool)
    return pool[self.random(#pool)]
end

function Graph.new(randomIndex)
    return setmetatable({
        random = randomIndex or math.random,
        lastSeen = {}, step = 0, depth = 0, lastHub = "hub2",
    }, Router)
end

function Router:next(request)
    local current = self.current
    local forced = Graph.spokeFamilies[request] == true
    local id
    if not current then
        id = "hub"
    elseif request == "hub" or (not forced and self.depth >= self.limit) then
        id = self.lastHub == "hub" and "hub2" or "hub"
    else
        local section = Graph.sections[current]
        local pool = {}
        local options = (forced or section.family == "hub") and spokes or section.to
        -- Avoid the last 4 visits. On a constrained route, relax only as needed.
        for gap = 4, 1, -1 do
            for _, candidate in ipairs(options) do
                local seen = self.lastSeen[candidate]
                if (not forced or Graph.sections[candidate].family == request)
                    and (not seen or self.step - seen >= gap) then
                    pool[#pool+1] = candidate
                end
            end
            if #pool > 0 then break end
        end
        id = choose(self, pool)
    end
    self.step = self.step + 1
    self.lastSeen[id] = self.step
    self.current = id
    if Graph.sections[id].family == "hub" then
        self.lastHub, self.depth, self.limit = id, 0, 1 + self.random(3)
    else
        self.depth = self.depth + 1
    end
    return id
end

return Graph
