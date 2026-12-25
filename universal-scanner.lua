-- =====================================================================
-- UNIVERSAL GAME SCANNER  (any Roblox game, read-only)
-- Finds what a game is made of and guesses its features:
--   * remotes (RemoteEvent / RemoteFunction / Unreliable) grouped by folder
--   * prompts (ProximityPrompt) and click targets (ClickDetector), with NPCs
--   * the player's screens (PlayerGui), buttons and the texts on them
--   * stats: leaderstats, player / character attributes
--   * game modules (ModuleScript names) and world areas / teleport spots
--   * FEATURES: shop, quests, daily rewards, fishing, pets, gacha, trading ...
--     each with the evidence it was guessed from
-- Live mode logs, as you play: remote traffic both ways (passed on first,
-- logged after), prompts you trigger, stat / attribute changes, new screens,
-- and anything NEW the game adds (an event's remotes, NPCs, prompts).
-- It never fires a remote by itself. The only actions are the ones you click:
-- "TP" to a prompt / NPC / area and "Use" a prompt.
-- Report: "Copy report" (clipboard) and "Save" (UniversalScan_<place>.txt).
-- =====================================================================

local S = {
	Players = game:GetService("Players"),
	RS = game:GetService("ReplicatedStorage"),
	UIS = game:GetService("UserInputService"),
	Run = game:GetService("RunService"),
	PPS = game:GetService("ProximityPromptService"),
	Http = game:GetService("HttpService"),
	data = {},          -- last scan
	log = {},           -- live log lines
	LOG_MAX = 600,
	live = false,
	conns = {},
	seenRemote = {},    -- remote -> true (live-connected)
	newThings = {},     -- things the game added after the first scan
	tab = "Features",
	alive = true,
}
S.LP = S.Players.LocalPlayer

-- One scanner at a time: running it again replaces the old window.
S.env = (getgenv and getgenv()) or _G
if S.env.UniversalScanner and S.env.UniversalScanner.Destroy then
	pcall(S.env.UniversalScanner.Destroy)
end
S.env.UniversalScanner = S

-- ---------------------------------------------------------------------
-- Feature keywords. Names are split into words first ("BuyPetEgg" -> buy,
-- pet, egg) and a keyword counts when a word is the keyword plus at most a
-- normal ending (sell -> sells, selling, seller; ore -> ores; but not
-- store, petal, rarely).
-- Two-word keywords ("game pass") match two words in a row, so "GamePass"
-- and "Game_Pass" both count; write the one-word spelling too ("gamepass")
-- for names like "Gamepass". Order = display order. Add your own freely --
-- avoid 1-2 letter keywords and very common words (fire, log, server ...).
-- ---------------------------------------------------------------------
S.FEATURES = {
	-- economy and progression
	{ "Shop / Store",          { "shop", "store", "buy", "purchase", "merchant", "vendor", "restock", "stock", "market", "mall",
		"cart", "checkout", "catalog", "bundle", "dealer", "dealership", "price" } },
	{ "Selling",               { "sell", "sold", "pawn", "quicksell", "cashout", "offer", "appraise", "appraisal" } },
	{ "Economy / Currency",    { "cash", "coin", "gem", "money", "currency", "diamond", "token", "credit", "gold", "bank",
		"wallet", "balance", "deposit", "withdraw", "salary", "income", "interest", "loan" } },
	{ "Monetization / Passes", { "gamepass", "game pass", "devproduct", "dev product", "robux", "premium", "vip", "donate",
		"donation", "receipt", "subscription", "starter pack", "paid" } },
	{ "Rebirth / Prestige",    { "rebirth", "prestige", "ascend", "ascension", "reincarnate", "transcend", "reset" } },
	{ "Levels / XP",           { "level", "levelup", "xp", "experience", "mastery", "rank up", "skill tree", "talent" } },
	{ "Boosts / Potions",      { "boost", "booster", "potion", "drink", "buff", "multiplier", "luck", "elixir", "consumable",
		"frenzy", "double" } },
	{ "Rarity / Mutations",    { "rarity", "rare", "epic", "legendary", "mythic", "mythical", "secret", "shiny", "rainbow",
		"golden", "mutation", "mutator", "variant", "corrupted", "void" } },
	-- rewards
	{ "Daily / Rewards",       { "daily", "weekly", "reward", "claim", "login", "streak", "gift", "chest", "playtime", "bonus",
		"calendar", "giveaway", "freebie", "free reward" } },
	{ "Codes",                 { "code", "redeem", "promo", "coupon", "voucher" } },
	{ "Gacha / Spins",         { "spin", "roll", "reroll", "gacha", "crate", "case", "lootbox", "loot box", "wheel", "summon",
		"banner", "lottery", "raffle", "mystery", "capsule", "pity", "unbox" } },
	{ "Achievements / Collection", { "achievement", "badge", "milestone", "collection", "collect", "museum", "exhibit", "album",
		"codex", "journal", "trophy" } },
	-- tasks
	{ "Quests / NPC tasks",    { "quest", "mission", "task", "objective", "dialog", "dialogue", "npc", "contract", "bounty",
		"errand", "chore", "talk" } },
	{ "Jobs / Deliveries",     { "job", "shift", "deliver", "delivery", "courier", "order", "package", "parcel", "customer",
		"cashier", "work" } },
	{ "Tutorial / Hints",      { "tutorial", "intro", "onboarding", "guide", "hint", "tip", "walkthrough" } },
	-- activities
	{ "Pets / Eggs",           { "pet", "egg", "hatch", "incubator", "companion", "familiar", "tame", "breed", "adopt" } },
	{ "Trading",               { "trade", "trading", "exchange", "swap", "barter" } },
	{ "Fishing",               { "fish", "fishing", "rod", "reel", "bait", "cast", "catch", "lure", "angler", "aquarium", "pond" } },
	{ "Farming / Garden",      { "plant", "seed", "harvest", "crop", "garden", "water", "grow", "sprinkler", "fertilizer",
		"soil", "sow", "orchard", "greenhouse", "watering can" } },
	{ "Mining / Digging",      { "mine", "mining", "ore", "pickaxe", "drill", "quarry", "excavate", "dig", "shovel", "geode" } },
	{ "Woodcutting",           { "chop", "lumber", "wood", "tree", "axe", "sawmill", "timber" } },
	{ "Cooking / Brewing",     { "cook", "recipe", "ingredient", "oven", "kitchen", "chef", "bake", "brew", "cauldron", "food" } },
	{ "Crafting / Upgrades",   { "craft", "forge", "upgrade", "enchant", "fuse", "merge", "evolve", "smelt", "refine",
		"assemble", "blueprint", "anvil" } },
	{ "Item care / Processing", { "wash", "clean", "repair", "grade", "grading", "polish", "restore", "authenticate", "locksmith",
		"unlock", "identify" } },
	{ "Combat / Skills",       { "attack", "damage", "hit", "hitbox", "weapon", "sword", "combat", "skill", "ability", "health",
		"kill", "gun", "shoot", "bullet", "ammo", "reload", "punch", "parry", "dodge", "block", "boss", "enemy", "mob",
		"dungeon", "raid", "pvp", "duel", "wave", "spell", "mana" } },
	{ "Survival / Needs",      { "hunger", "thirst", "stamina", "energy", "sleep", "oxygen", "survival", "eat", "temperature" } },
	{ "Auctions / Bidding",    { "auction", "bid", "bidding", "gavel", "auctioneer" } },
	{ "Building / Plots / Tycoon", { "build", "building", "plot", "house", "furniture", "decor", "placement", "place item",
		"tycoon", "dropper", "conveyor", "upgrader", "base", "shelf", "display" } },
	{ "Inventory / Equip",     { "inventory", "equip", "unequip", "backpack", "hotbar", "item", "storage", "loadout", "stash",
		"slot", "tool" } },
	{ "Character / Cosmetics", { "outfit", "skin", "cosmetic", "avatar", "accessory", "hat", "emote", "morph", "wardrobe",
		"customize", "customise", "aura", "title" } },
	-- world
	{ "Vehicles",              { "vehicle", "car", "drive", "driver", "boat", "spawncar", "truck", "bike", "kart", "plane",
		"heli", "helicopter", "ride", "mount", "garage", "sleigh" } },
	{ "Racing",                { "race", "racing", "lap", "checkpoint", "finish line", "podium", "speedrun" } },
	{ "Teleport / Areas",      { "teleport", "travel", "portal", "zone", "area", "world", "island", "map", "region", "warp",
		"realm", "biome", "dimension", "gps", "waypoint", "spawn point" } },
	{ "Weather / Day-night",   { "weather", "storm", "rain", "snow", "blizzard", "night", "dawn", "dusk", "clock", "moon",
		"moonlit", "sunset" } },
	{ "Events / Seasons",      { "season", "festival", "halloween", "christmas", "xmas", "winter", "easter", "summer",
		"advent", "valentine", "thanksgiving", "anniversary", "new year", "lunar", "spooky", "festive", "holiday",
		"limited", "admin abuse" } },
	{ "Minigames",             { "minigame", "mini game", "timing", "qte", "puzzle", "clicker", "obby", "parkour", "maze",
		"trivia", "quiz", "rhythm", "memory", "bowling", "billiards", "arcade", "carnival", "roulette", "slots" } },
	{ "Music / Radio",         { "music", "radio", "boombox", "jukebox", "song", "playlist" } },
	-- social and players
	{ "Clans / Teams",         { "clan", "guild", "team", "party", "group", "faction", "crew", "alliance" } },
	{ "Social / Friends",      { "friend", "invite", "follow", "chat", "message", "mail", "secret santa", "gifting", "like" } },
	{ "Leaderboards",          { "leaderboard", "ranking", "rank", "highscore", "high score", "ladder" } },
	{ "Police / Jail / Crime", { "police", "jail", "prison", "arrest", "wanted", "chase", "cop", "heist", "robbery", "rob",
		"crime", "bail", "seized", "handcuff" } },
	-- systems (good to know before automating anything)
	{ "Afk / Idle",            { "afk", "idle", "offline", "autoclick", "auto click" } },
	{ "Settings",              { "setting", "settings", "option", "graphics", "volume", "keybind", "sensitivity", "preference" } },
	{ "Notifications",         { "notify", "notification", "toast", "popup", "announce", "announcement", "banner" } },
	{ "Data / Saving",         { "save", "data", "profile", "sync", "datastore", "load" } },
	{ "Admin / Moderation",    { "admin", "moderator", "command", "cmd", "kick", "ban", "report", "warn" } },
	{ "Anti-cheat signals",    { "anticheat", "anti cheat", "cheat", "exploit", "detect", "detection", "audit", "integrity",
		"sanity", "flag", "suspicious", "honeypot" } },
}

-- ---------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------
function S.Path(inst)
	local ok, p = pcall(function() return inst:GetFullName() end)
	return ok and p or tostring(inst)
end

function S.Short(inst)
	local p = S.Path(inst)
	p = p:gsub("^ReplicatedStorage%.", "RS.")
	p = p:gsub("^Workspace%.", "WS.")
	p = p:gsub("^Players%.[^%.]+%.PlayerGui%.", "PG.")
	return p
end

function S.Pos(inst)
	local ok, pos = pcall(function()
		if inst:IsA("BasePart") then return inst.Position end
		if inst:IsA("Model") then return inst:GetPivot().Position end
		if inst:IsA("Attachment") then return inst.WorldPosition end
		local p = inst:FindFirstAncestorWhichIsA("BasePart")
		if p then return p.Position end
		local m = inst:FindFirstAncestorWhichIsA("Model")
		return m and m:GetPivot().Position
	end)
	return ok and pos or nil
end

function S.V3(v)
	return v and string.format("%.0f, %.0f, %.0f", v.X, v.Y, v.Z) or "?"
end

function S.Value(v, depth)
	depth = depth or 0
	local t = typeof(v)
	if t == "Instance" then return "<" .. v.ClassName .. " " .. S.Short(v) .. ">" end
	if t == "string" then return string.format("%q", #v > 80 and (v:sub(1, 80) .. "...") or v) end
	if t == "Vector3" then return "V3(" .. S.V3(v) .. ")" end
	if t == "CFrame" then return "CF(" .. S.V3(v.Position) .. ")" end
	if t ~= "table" then return tostring(v) end
	if depth >= 2 then return "{...}" end
	local parts, n = {}, 0
	for k, x in pairs(v) do
		n = n + 1
		if n > 12 then table.insert(parts, "...") break end
		table.insert(parts, tostring(k) .. "=" .. S.Value(x, depth + 1))
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

function S.Args(...)
	local a = table.pack(...)
	local out = {}
	for i = 1, a.n do table.insert(out, S.Value(a[i])) end
	return table.concat(out, ", ")
end

-- Names split into words: "BuyPetEgg" -> buy, pet, egg; "sell_all" ->
-- sell, all; "RemoteEvent2" -> remote, event. A keyword counts only at the
-- start of a word, so "ore" no longer matches "store" and "car" no longer
-- matches "scary" -- with plain substring search, almost every game showed
-- Mining, Vehicles and Combat.
S.wordCache = {}
function S.Words(text)
	text = tostring(text or "")
	local cached = S.wordCache[text]
	if cached then return cached end
	local spaced = text:gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2"):gsub("[^%a]+", " ")
	local words = {}
	for w in string.gmatch(string.lower(spaced), "%a+") do table.insert(words, w) end
	if #text < 200 then S.wordCache[text] = words end
	return words
end

S.ENDINGS = { [""] = true, s = true, es = true, d = true, ed = true, r = true, er = true, ers = true, ing = true,
	ings = true, y = true, ion = true, ions = true, ment = true, ments = true }
function S.KwMatch(word, kw)
	return string.sub(word, 1, #kw) == kw and S.ENDINGS[string.sub(word, #kw + 1)] == true
end

function S.Classify(text)
	local hits = {}
	local words = S.Words(text)
	if #words == 0 then return hits end
	-- two words in a row, for keywords like "game pass"
	local pairs2
	for i, f in ipairs(S.FEATURES) do
		for _, kw in ipairs(f[2]) do
			if string.find(kw, " ", 1, true) then
				if not pairs2 then
					pairs2 = {}
					for k = 1, #words - 1 do table.insert(pairs2, words[k] .. " " .. words[k + 1]) end
				end
				for _, p in ipairs(pairs2) do
					if S.KwMatch(p, kw) then
						hits[i] = kw
						break
					end
				end
			else
				for _, w in ipairs(words) do
					if S.KwMatch(w, kw) then
						hits[i] = kw
						break
					end
				end
			end
			if hits[i] then break end
		end
	end
	return hits
end

function S.Clock()
	local ok, t = pcall(function() return game:GetService("Lighting").ClockTime end)
	return ok and string.format("%02d:%02d", math.floor(t), math.floor((t % 1) * 60)) or "?"
end

function S.Log(kind, text)
	local line = string.format("%s  %-6s %s", os.date("%H:%M:%S"), kind, text)
	table.insert(S.log, line)
	if #S.log > S.LOG_MAX then table.remove(S.log, 1) end
	if S.tab == "Live" and S.Refresh then S.dirty = true end
end

-- ---------------------------------------------------------------------
-- SCAN
-- ---------------------------------------------------------------------
function S.ScanRemotes()
	local list, folders = {}, {}
	local roots = { S.RS, workspace, S.LP:FindFirstChild("PlayerScripts"), S.LP:FindFirstChild("PlayerGui"),
		S.LP.Character }
	local seen = {}
	for _, root in ipairs(roots) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if not seen[d] and (d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent")) then
					seen[d] = true
					local folder = d.Parent and S.Short(d.Parent) or "?"
					folders[folder] = (folders[folder] or 0) + 1
					table.insert(list, { inst = d, name = d.Name, class = d.ClassName, folder = folder })
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.folder ~= b.folder then return a.folder < b.folder end
		return a.name < b.name
	end)
	return list, folders
end

-- One pass over the workspace feeds prompts, NPCs and spots (big games
-- have 100k+ instances; three passes tripled the scan time).
function S.ScanPrompts(all)
	local prompts, clicks = {}, {}
	for _, d in ipairs(all) do
		if d:IsA("ProximityPrompt") then
			local model = d:FindFirstAncestorWhichIsA("Model")
			local npc = model and model:FindFirstChildOfClass("Humanoid") and not S.Players:GetPlayerFromCharacter(model)
			table.insert(prompts, {
				inst = d, action = d.ActionText, object = d.ObjectText, hold = d.HoldDuration,
				range = d.MaxActivationDistance, enabled = d.Enabled, pos = S.Pos(d),
				owner = model and model.Name or (d.Parent and d.Parent.Name) or "?",
				npc = npc and model or nil, path = S.Short(d),
			})
		elseif d:IsA("ClickDetector") then
			table.insert(clicks, { inst = d, owner = d.Parent and d.Parent.Name or "?", pos = S.Pos(d), path = S.Short(d),
				range = d.MaxActivationDistance })
		end
	end
	table.sort(prompts, function(a, b) return (a.action .. a.owner) < (b.action .. b.owner) end)
	return prompts, clicks
end

function S.ScanNPCs(all)
	local npcs, seen = {}, {}
	for _, h in ipairs(all) do
		if h:IsA("Humanoid") then
			local m = h.Parent
			if m and m:IsA("Model") and not seen[m] and not S.Players:GetPlayerFromCharacter(m) then
				seen[m] = true
				local prompt = m:FindFirstChildWhichIsA("ProximityPrompt", true)
				table.insert(npcs, { inst = m, name = m.Name, pos = S.Pos(m),
					prompt = prompt and (prompt.ActionText ~= "" and prompt.ActionText or prompt.Name) or nil })
			end
		end
	end
	table.sort(npcs, function(a, b)
		if (a.prompt ~= nil) ~= (b.prompt ~= nil) then return a.prompt ~= nil end
		return a.name < b.name
	end)
	return npcs
end

function S.ScanGui()
	local screens = {}
	local pg = S.LP:FindFirstChild("PlayerGui")
	for _, g in ipairs(pg and pg:GetChildren() or {}) do
		if g:IsA("ScreenGui") and g.Name ~= "UniversalScannerGui" then
			local buttons, texts = {}, {}
			for _, d in ipairs(g:GetDescendants()) do
				if d:IsA("GuiButton") then
					local t = d:IsA("TextButton") and d.Text or d.Name
					if #buttons < 25 and t ~= "" then table.insert(buttons, t) end
				elseif d:IsA("TextLabel") and d.Text ~= "" and #texts < 12 and #d.Text < 60 then
					table.insert(texts, d.Text)
				end
			end
			table.insert(screens, { inst = g, name = g.Name, enabled = g.Enabled, buttons = buttons, texts = texts })
		end
	end
	table.sort(screens, function(a, b) return a.name < b.name end)
	return screens
end

function S.ScanStats()
	local out = {}
	local ls = S.LP:FindFirstChild("leaderstats")
	for _, v in ipairs(ls and ls:GetChildren() or {}) do
		if v:IsA("ValueBase") then table.insert(out, { kind = "leaderstat", name = v.Name, value = tostring(v.Value) }) end
	end
	for k, v in pairs(S.LP:GetAttributes()) do
		table.insert(out, { kind = "player attr", name = k, value = S.Value(v) })
	end
	local ch = S.LP.Character
	for k, v in pairs(ch and ch:GetAttributes() or {}) do
		table.insert(out, { kind = "char attr", name = k, value = S.Value(v) })
	end
	for _, v in ipairs(S.LP:GetChildren()) do
		if v:IsA("ValueBase") then table.insert(out, { kind = "player value", name = v.Name, value = tostring(v.Value) }) end
		if v:IsA("Folder") and v.Name ~= "leaderstats" then
			for _, x in ipairs(v:GetChildren()) do
				if x:IsA("ValueBase") then
					table.insert(out, { kind = v.Name, name = x.Name, value = tostring(x.Value) })
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then return a.kind < b.kind end
		return a.name < b.name
	end)
	return out
end

function S.ScanModules()
	local out = {}
	for _, d in ipairs(S.RS:GetDescendants()) do
		if d:IsA("ModuleScript") then table.insert(out, { inst = d, name = d.Name, path = S.Short(d) }) end
	end
	table.sort(out, function(a, b) return a.path < b.path end)
	return out
end

-- Areas: big named groups at the top of the workspace, spawn points, and
-- anything named like a teleporter / portal / zone.
function S.ScanAreas(all)
	local out, seen = {}, {}
	local function add(inst, why)
		if seen[inst] then return end
		seen[inst] = true
		local pos = S.Pos(inst)
		if pos then table.insert(out, { inst = inst, name = inst.Name, pos = pos, why = why }) end
	end
	for _, c in ipairs(workspace:GetChildren()) do
		if (c:IsA("Folder") or c:IsA("Model")) and #c:GetChildren() > 0 and c ~= S.LP.Character
			and not S.Players:GetPlayerFromCharacter(c) and c.Name ~= "Camera" then
			if c:IsA("Model") then add(c, "top-level model") end
			if c:IsA("Folder") then
				for _, sub in ipairs(c:GetChildren()) do
					if sub:IsA("Model") or sub:IsA("Folder") then
						if #out < 120 then add(sub, "in " .. c.Name) end
					end
				end
			end
		end
	end
	for _, d in ipairs(all) do
		if d:IsA("SpawnLocation") then
			add(d, "spawn")
		elseif d:IsA("BasePart") then
			local l = string.lower(d.Name)
			if string.find(l, "teleport", 1, true) or string.find(l, "portal", 1, true) then add(d, "teleporter") end
		end
	end
	return out
end

-- Features: every name / text scanned adds evidence to the categories it
-- matches; a category with enough evidence is listed as a feature.
function S.InferFeatures(d)
	local ev = {}
	for i in ipairs(S.FEATURES) do ev[i] = { score = 0, items = {} } end
	local function note(text, weight, label)
		for i in pairs(S.Classify(text)) do
			ev[i].score = ev[i].score + weight
			if #ev[i].items < 8 then table.insert(ev[i].items, label) end
		end
	end
	for _, r in ipairs(d.remotes) do note(r.name .. " " .. r.folder, 3, "remote " .. r.name) end
	for _, p in ipairs(d.prompts) do note(p.action .. " " .. p.object .. " " .. p.owner, 2, "prompt '" .. p.action .. "' on " .. p.owner) end
	for _, n in ipairs(d.npcs) do if n.prompt then note(n.name, 1, "NPC " .. n.name) end end
	for _, g in ipairs(d.gui) do
		note(g.name, 2, "screen " .. g.name)
		for _, b in ipairs(g.buttons) do note(b, 1, "button '" .. b .. "' (" .. g.name .. ")") end
	end
	for _, m in ipairs(d.modules) do note(m.name, 2, "module " .. m.name) end
	for _, s in ipairs(d.stats) do note(s.name, 1, s.kind .. " " .. s.name) end
	local out = {}
	for i, f in ipairs(S.FEATURES) do
		if ev[i].score >= 3 then
			table.insert(out, { name = f[1], score = ev[i].score, items = ev[i].items })
		end
	end
	table.sort(out, function(a, b) return a.score > b.score end)
	return out
end

function S.Scan()
	local t0 = os.clock()
	local d = {}
	d.remotes, d.remoteFolders = S.ScanRemotes()
	local all = workspace:GetDescendants()
	d.prompts, d.clicks = S.ScanPrompts(all)
	d.npcs = S.ScanNPCs(all)
	d.gui = S.ScanGui()
	d.stats = S.ScanStats()
	d.modules = S.ScanModules()
	d.areas = S.ScanAreas(all)
	d.instances = #all
	d.streaming = workspace.StreamingEnabled
	d.features = S.InferFeatures(d)
	d.took = os.clock() - t0
	d.at = os.date("%Y-%m-%d %H:%M:%S")
	S.data = d
	return d
end

-- ---------------------------------------------------------------------
-- REPORT
-- ---------------------------------------------------------------------
function S.GameName()
	local ok, info = pcall(function()
		return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
	end)
	return ok and info and info.Name or ("place " .. tostring(game.PlaceId))
end

function S.Report()
	local d = S.data
	local o = {}
	local function add(s) table.insert(o, s) end
	add("=== UNIVERSAL GAME SCAN: " .. S.GameName() .. " | place " .. game.PlaceId .. " | game " .. game.GameId)
	add(string.format("scanned %s in %.2fs | %d world instances | game clock %s | players %d%s", d.at or "?", d.took or 0,
		d.instances or 0, S.Clock(), #S.Players:GetPlayers(),
		d.streaming and " | StreamingEnabled: only the world near you is loaded -- rescan in other areas" or ""))
	add("")
	add("== FEATURES (guessed from names and texts, strongest first)")
	for _, f in ipairs(d.features or {}) do
		add(string.format("  %-22s score %d", f.name, f.score))
		for _, it in ipairs(f.items) do add("      - " .. it) end
	end
	add("")
	add("== REMOTES (" .. #(d.remotes or {}) .. ")")
	local last
	for _, r in ipairs(d.remotes or {}) do
		if r.folder ~= last then add("  [" .. r.folder .. "]") last = r.folder end
		add("    " .. r.name .. "  (" .. r.class .. ")")
	end
	if next(S.usage) then
		add("")
		add("== REMOTES USED WHILE LIVE (count in/out, last call)")
		local list = {}
		for _, u in pairs(S.usage) do table.insert(list, u) end
		table.sort(list, function(a, b) return (a.inn + a.out) > (b.inn + b.out) end)
		for _, u in ipairs(list) do add(string.format("  %s  in %d / out %d  | last %s", u.key, u.inn, u.out, u.last)) end
	end
	add("")
	add("== PROMPTS (" .. #(d.prompts or {}) .. ")")
	for _, p in ipairs(d.prompts or {}) do
		add(string.format("  '%s' %s on %s | hold %.1fs range %.0f %s | at %s | %s", p.action, p.object ~= "" and ("(" .. p.object .. ")") or "",
			p.owner, p.hold, p.range, p.enabled and "" or "[off]", S.V3(p.pos), p.path))
	end
	if #(d.clicks or {}) > 0 then
		add("== CLICK TARGETS (" .. #d.clicks .. ")")
		for _, c in ipairs(d.clicks) do add("  " .. c.owner .. " | at " .. S.V3(c.pos) .. " | " .. c.path) end
	end
	add("")
	add("== NPCs (" .. #(d.npcs or {}) .. ")")
	for _, n in ipairs(d.npcs or {}) do
		add("  " .. n.name .. (n.prompt and (" [" .. n.prompt .. "]") or "") .. " at " .. S.V3(n.pos))
	end
	add("")
	add("== SCREENS (" .. #(d.gui or {}) .. ")")
	for _, g in ipairs(d.gui or {}) do
		add("  " .. g.name .. (g.enabled and "" or " [hidden]"))
		if #g.buttons > 0 then add("      buttons: " .. table.concat(g.buttons, " | ")) end
		if #g.texts > 0 then add("      texts: " .. table.concat(g.texts, " | ")) end
	end
	add("")
	add("== STATS (" .. #(d.stats or {}) .. ")")
	for _, s in ipairs(d.stats or {}) do add("  " .. s.kind .. "  " .. s.name .. " = " .. s.value) end
	add("")
	add("== MODULES (" .. #(d.modules or {}) .. ")")
	for _, m in ipairs(d.modules or {}) do add("  " .. m.path) end
	add("")
	add("== AREAS / SPOTS (" .. #(d.areas or {}) .. ")")
	for _, a in ipairs(d.areas or {}) do add("  " .. a.name .. " (" .. a.why .. ") at " .. S.V3(a.pos)) end
	if next(S.newThings) then
		add("")
		add("== ADDED BY THE GAME SINCE THE FIRST SCAN")
		for _, line in ipairs(S.newThings) do add("  " .. line) end
	end
	if #S.log > 0 then
		add("")
		add("== LIVE LOG (last " .. math.min(#S.log, 300) .. ")")
		for i = math.max(1, #S.log - 299), #S.log do add("  " .. S.log[i]) end
	end
	return table.concat(o, "\n")
end

function S.Copy()
	local text = S.Report()
	local clip = setclipboard or toclipboard or (syn and syn.write_clipboard)
	if type(clip) == "function" then pcall(clip, text) end
	print(text)
	S.Toast(type(clip) == "function" and "Report copied to clipboard" or "No clipboard here -- printed to the console (F9)")
end

function S.Save()
	if type(writefile) ~= "function" then S.Toast("This executor cannot save files") return end
	local name = "UniversalScan_" .. tostring(game.PlaceId) .. ".txt"
	local ok = pcall(writefile, name, S.Report())
	S.Toast(ok and ("Saved " .. name) or "Save failed")
end

-- ---------------------------------------------------------------------
-- LIVE MODE
-- ---------------------------------------------------------------------
function S.Track(c) table.insert(S.conns, c) return c end

-- How each remote was used while live: count + last arguments, both
-- directions. This is the part that tells you how to automate a feature.
S.usage = {}
function S.Use(inst, dir, args)
	local key = S.Short(inst)
	local u = S.usage[key]
	if not u then
		u = { key = key, inn = 0, out = 0 }
		S.usage[key] = u
	end
	if dir == "IN" then u.inn = u.inn + 1 else u.out = u.out + 1 end
	u.last = dir .. " (" .. args .. ")"
	u.at = os.clock()
end

function S.WatchRemote(r)
	if S.seenRemote[r] then return end
	S.seenRemote[r] = true
	if r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent") then
		S.Track(r.OnClientEvent:Connect(function(...)
			if S.live then
				local args = S.Args(...)
				S.Use(r, "IN", args)
				S.Log("IN", S.Short(r) .. "  (" .. args .. ")")
			end
		end))
	end
end

function S.OnOutgoing(self, m, packed, res)
	local args = S.Args(table.unpack(packed, 1, packed.n))
	S.Use(self, "OUT", args)
	S.Log("OUT", S.Short(self) .. ":" .. m .. "(" .. args .. ")"
		.. (m == "InvokeServer" and ("  ->  " .. S.Args(table.unpack(res, 1, res.n))) or ""))
end

-- Which on-screen button a click / tap landed on (maps buttons to remotes).
function S.ClickedButton(pos)
	local pg = S.LP:FindFirstChild("PlayerGui")
	if not pg then return nil end
	for _, o in ipairs(pg:GetGuiObjectsAtPosition(pos.X, pos.Y)) do
		if o:IsA("GuiButton") and o.Visible then
			local sg = o:FindFirstAncestorWhichIsA("ScreenGui")
			if not sg or sg.Name ~= "UniversalScannerGui" then return o end
		end
	end
	return nil
end

function S.StartLive()
	if S.liveStarted then S.live = true return end
	S.liveStarted, S.live = true, true
	for _, r in ipairs(S.data.remotes or {}) do S.WatchRemote(r.inst) end
	-- Outgoing calls: passed on to the game first, logged afterwards.
	local env = S.env
	if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
		if not env.UniversalScannerHooked then
			env.UniversalScannerHooked = true
			local old
			old = hookmetamethod(game, "__namecall", function(self, ...)
				local m = getnamecallmethod()
				local cur = env.UniversalScanner
				if cur and cur.live and cur.alive and (m == "FireServer" or m == "InvokeServer")
					and not (type(checkcaller) == "function" and checkcaller()) then
					-- Forward FIRST and untouched: describing the arguments uses
					-- ":" calls (GetFullName), which would replace the method
					-- name of the call being forwarded.
					local packed = table.pack(...)
					local res = table.pack(old(self, ...))
					task.spawn(function()
						pcall(cur.OnOutgoing, self, m, packed, res)
					end)
					return table.unpack(res, 1, res.n)
				end
				return old(self, ...)
			end)
		end
	else
		S.Log("INFO", "this executor has no hookmetamethod: outgoing calls are not logged")
	end
	S.Track(S.PPS.PromptTriggered:Connect(function(p, who)
		if S.live and who == S.LP then
			S.Log("PROMPT", "'" .. p.ActionText .. "' " .. p.ObjectText .. " on " .. S.Short(p) .. " at " .. S.V3(S.Pos(p)))
		end
	end))
	S.Track(S.UIS.InputBegan:Connect(function(input)
		if not S.live then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			local b = S.ClickedButton(Vector2.new(input.Position.X, input.Position.Y))
			if b then
				local label = b:IsA("TextButton") and b.Text ~= "" and (" '" .. b.Text .. "'") or ""
				S.Log("CLICK", "button " .. S.Short(b) .. label)
			end
		end
	end))
	S.Track(S.LP.AttributeChanged:Connect(function(k)
		if S.live then S.Log("STAT", "attr " .. k .. " = " .. S.Value(S.LP:GetAttribute(k))) end
	end))
	local ls = S.LP:FindFirstChild("leaderstats")
	for _, v in ipairs(ls and ls:GetChildren() or {}) do
		if v:IsA("ValueBase") then
			S.Track(v.Changed:Connect(function(val)
				if S.live then S.Log("STAT", "leaderstat " .. v.Name .. " = " .. tostring(val)) end
			end))
		end
	end
	local pg = S.LP:FindFirstChild("PlayerGui")
	if pg then
		S.Track(pg.ChildAdded:Connect(function(g)
			if S.live and g:IsA("ScreenGui") and g.Name ~= "UniversalScannerGui" then S.Log("GUI", "new screen " .. g.Name) end
		end))
	end
	-- New things the game adds (events, NPCs, prompts, remotes).
	local function added(d)
		if not S.alive then return end
		if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
			S.WatchRemote(d)
			local line = "remote " .. S.Short(d) .. " (" .. d.ClassName .. ")"
			table.insert(S.newThings, os.date("%H:%M:%S") .. "  " .. line)
			if S.live then S.Log("NEW", line) end
		elseif d:IsA("ProximityPrompt") then
			local line = "prompt '" .. d.ActionText .. "' on " .. S.Short(d) .. " at " .. S.V3(S.Pos(d))
			if not S.promptSeen then S.promptSeen = {} end
			local key = S.Short(d)
			if not S.promptSeen[key] then
				S.promptSeen[key] = true
				table.insert(S.newThings, os.date("%H:%M:%S") .. "  " .. line)
				if S.live then S.Log("NEW", line) end
			end
		end
	end
	for _, p in ipairs(S.data.prompts or {}) do
		if not S.promptSeen then S.promptSeen = {} end
		S.promptSeen[p.path] = true
	end
	S.Track(S.RS.DescendantAdded:Connect(added))
	S.Track(workspace.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") or d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then task.defer(added, d) end
	end))
	S.Log("INFO", "live log on: " .. #(S.data.remotes or {}) .. " remotes watched")
end

-- ---------------------------------------------------------------------
-- ACTIONS (only when you click them)
-- ---------------------------------------------------------------------
function S.TP(pos)
	local ch = S.LP.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root and pos then
		root.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

function S.UsePrompt(p)
	if not p or not p.Parent then return end
	S.TP((S.Pos(p) or Vector3.zero) + Vector3.new(2, 0, 2))
	task.wait(0.4)
	if type(fireproximityprompt) == "function" then
		pcall(fireproximityprompt, p)
	else
		pcall(function()
			p:InputHoldBegin()
			task.wait(p.HoldDuration + 0.05)
			p:InputHoldEnd()
		end)
	end
end

-- ---------------------------------------------------------------------
-- WINDOW
-- ---------------------------------------------------------------------
S.C = {
	bg = Color3.fromRGB(22, 24, 30), panel = Color3.fromRGB(30, 33, 41), row = Color3.fromRGB(37, 41, 51),
	rowAlt = Color3.fromRGB(33, 36, 45), line = Color3.fromRGB(55, 60, 74), text = Color3.fromRGB(226, 230, 238),
	dim = Color3.fromRGB(140, 148, 165), accent = Color3.fromRGB(94, 160, 255), good = Color3.fromRGB(96, 200, 140),
	warn = Color3.fromRGB(240, 180, 80),
}

function S.New(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end

function S.Round(o, r)
	S.New("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o)
	return o
end

function S.Button(parent, text, w, cb, color)
	local b = S.Round(S.New("TextButton", {
		Size = UDim2.new(0, w, 0, 24), BackgroundColor3 = color or S.C.row, Text = text, TextColor3 = S.C.text,
		Font = Enum.Font.GothamMedium, TextSize = 12, AutoButtonColor = true, BorderSizePixel = 0,
	}, parent), 5)
	b.MouseButton1Click:Connect(function() task.spawn(cb) end)
	return b
end

function S.BuildUi()
	local host = (gethui and gethui()) or game:GetService("CoreGui")
	local okHost = pcall(function() local _ = host.Name end)
	if not okHost then host = S.LP:WaitForChild("PlayerGui") end
	local old = host:FindFirstChild("UniversalScannerGui")
	if old then old:Destroy() end
	local gui = S.New("ScreenGui", { Name = "UniversalScannerGui", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true, DisplayOrder = 999 })
	-- Some executors refuse CoreGui: fall back to the PlayerGui.
	if not pcall(function() gui.Parent = host end) or gui.Parent == nil then
		gui.Parent = S.LP:WaitForChild("PlayerGui")
	end
	S.gui = gui
	local cam = workspace.CurrentCamera
	local vw = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local W, H = math.min(560, vw.X - 24), math.min(420, vw.Y - 60)
	local win = S.Round(S.New("Frame", { Size = UDim2.fromOffset(W, H), Position = UDim2.fromOffset(vw.X - W - 16, 60),
		BackgroundColor3 = S.C.bg, BorderSizePixel = 0 }, gui), 10)
	S.New("UIStroke", { Color = S.C.line, Thickness = 1 }, win)
	S.win = win

	-- Title bar (drag to move)
	local bar = S.New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1 }, win)
	S.New("TextLabel", { Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(12, 0), BackgroundTransparency = 1,
		Text = "Universal Scanner", TextColor3 = S.C.text, Font = Enum.Font.GothamBold, TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left }, bar)
	S.sub = S.New("TextLabel", { Size = UDim2.new(1, -240, 1, 0), Position = UDim2.fromOffset(140, 0), BackgroundTransparency = 1,
		Text = "", TextColor3 = S.C.dim, Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd }, bar)
	local mini = S.Button(bar, "–", 26, function()
		S.minimized = not S.minimized
		for _, c in ipairs(win:GetChildren()) do
			if c ~= bar and c:IsA("GuiObject") then c.Visible = not S.minimized end
		end
		win.Size = S.minimized and UDim2.fromOffset(W, 34) or UDim2.fromOffset(W, H)
	end)
	mini.Position = UDim2.new(1, -64, 0, 5)
	local close = S.Button(bar, "×", 26, function() S.Destroy() end, Color3.fromRGB(120, 50, 55))
	close.Position = UDim2.new(1, -34, 0, 5)
	do
		local dragging, start, startPos
		bar.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				dragging, start, startPos = true, i.Position, win.Position
			end
		end)
		S.Track(S.UIS.InputChanged:Connect(function(i)
			if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
				local dlt = i.Position - start
				win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + dlt.X, startPos.Y.Scale, startPos.Y.Offset + dlt.Y)
			end
		end))
		S.Track(S.UIS.InputEnded:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
		end))
	end

	-- Tabs
	local tabs = S.New("ScrollingFrame", { Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 36),
		BackgroundTransparency = 1, ScrollBarThickness = 0, CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X }, win)
	S.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }, tabs)
	S.tabButtons = {}
	for _, name in ipairs({ "Features", "Remotes", "Prompts", "NPCs", "Screens", "Stats", "Modules", "Areas", "Live" }) do
		local b = S.Button(tabs, name, math.max(56, #name * 8 + 16), function()
			S.tab = name
			S.Refresh()
		end)
		S.tabButtons[name] = b
	end

	-- Filter box
	S.filter = S.Round(S.New("TextBox", { Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 68),
		BackgroundColor3 = S.C.panel, Text = "", PlaceholderText = "Filter (type to narrow the list)…",
		TextColor3 = S.C.text, PlaceholderColor3 = S.C.dim, Font = Enum.Font.Gotham, TextSize = 12, ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left, BorderSizePixel = 0 }, win), 5)
	S.New("UIPadding", { PaddingLeft = UDim.new(0, 8) }, S.filter)
	S.filter:GetPropertyChangedSignal("Text"):Connect(function() S.Refresh() end)

	-- List
	S.list = S.Round(S.New("ScrollingFrame", { Size = UDim2.new(1, -20, 1, -136), Position = UDim2.fromOffset(10, 96),
		BackgroundColor3 = S.C.panel, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = S.C.line,
		CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y }, win), 6)
	S.New("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, S.list)
	S.New("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 8) }, S.list)

	-- Bottom buttons
	local foot = S.New("Frame", { Size = UDim2.new(1, -20, 0, 28), Position = UDim2.new(0, 10, 1, -34), BackgroundTransparency = 1 }, win)
	S.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, foot)
	S.Button(foot, "Rescan", 70, function() S.Scan() S.Refresh() S.Toast("Rescanned") end, S.C.accent)
	S.liveBtn = S.Button(foot, "Live log: off", 96, function()
		if S.live then S.live = false else S.StartLive() end
		S.liveBtn.Text = S.live and "Live log: ON" or "Live log: off"
		S.liveBtn.BackgroundColor3 = S.live and S.C.good or S.C.row
	end)
	S.Button(foot, "Copy report", 92, S.Copy)
	S.Button(foot, "Save", 56, S.Save)
	S.Button(foot, "Clear log", 74, function() table.clear(S.log) S.Refresh() end)

	S.toast = S.Round(S.New("TextLabel", { Size = UDim2.new(0, 260, 0, 26), Position = UDim2.new(0.5, -130, 1, -70),
		BackgroundColor3 = S.C.accent, TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamMedium, TextSize = 12,
		Text = "", Visible = false, BorderSizePixel = 0 }, win), 6)
end

function S.Toast(text)
	if not S.toast then return end
	S.toast.Text = text
	S.toast.Visible = true
	S.toastAt = os.clock()
	task.delay(2.5, function()
		if S.toast and os.clock() - S.toastAt >= 2.4 then S.toast.Visible = false end
	end)
end

-- One list row: text on the left, optional small buttons on the right.
function S.Row(i, text, color, actions)
	local f = S.New("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = (i % 2 == 0) and S.C.row or S.C.rowAlt, BorderSizePixel = 0, LayoutOrder = i }, S.list)
	S.Round(f, 4)
	local right = actions and (#actions * 46) or 0
	S.New("TextLabel", { Size = UDim2.new(1, -(right + 10), 0, 0), Position = UDim2.fromOffset(8, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = text, TextColor3 = color or S.C.text,
		Font = Enum.Font.Code, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
		RichText = false }, f)
	S.New("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, f)
	for k, a in ipairs(actions or {}) do
		local b = S.Button(f, a[1], 42, a[2], S.C.panel)
		b.Size = UDim2.fromOffset(42, 20)
		b.Position = UDim2.new(1, -(k * 46), 0, 2)
	end
end

function S.Refresh()
	if not S.list then return end
	for _, c in ipairs(S.list:GetChildren()) do
		if c:IsA("Frame") then c:Destroy() end
	end
	for name, b in pairs(S.tabButtons) do
		b.BackgroundColor3 = (name == S.tab) and S.C.accent or S.C.row
	end
	local d = S.data
	local f = string.lower(S.filter and S.filter.Text or "")
	local i, cap = 0, 250
	local function row(text, color, actions)
		if f ~= "" and not string.find(string.lower(text), f, 1, true) then return end
		i = i + 1
		if i <= cap then S.Row(i, text, color, actions) end
	end
	S.sub.Text = string.format("%s · %d remotes · %d prompts · %d NPCs", S.gameName or "", #(d.remotes or {}),
		#(d.prompts or {}), #(d.npcs or {}))
	if S.tab == "Features" then
		if d.streaming then
			row("This game streams the world: only what is near you is loaded. Rescan in other areas, or keep Live log on to catch new things.", S.C.warn)
		end
		if #(d.features or {}) == 0 then row("No features recognised yet. Rescan once you are in the game proper.", S.C.dim) end
		for _, ft in ipairs(d.features or {}) do
			row(string.format("%s   (score %d)", ft.name, ft.score), S.C.good)
			for _, it in ipairs(ft.items) do row("    " .. it, S.C.dim) end
		end
	elseif S.tab == "Remotes" then
		local last
		for _, r in ipairs(d.remotes or {}) do
			if r.folder ~= last then row("[" .. r.folder .. "]", S.C.accent) last = r.folder end
			local tags = {}
			for idx in pairs(S.Classify(r.name)) do table.insert(tags, S.FEATURES[idx][1]) end
			local u = S.usage[S.Short(r.inst)]
			row("  " .. r.name .. "  · " .. (r.class:gsub("Remote", "")) .. (#tags > 0 and ("  → " .. table.concat(tags, ", ")) or "")
				.. (u and string.format("  · used in %d / out %d", u.inn, u.out) or ""), u and S.C.good or nil)
			if u then row("      last: " .. u.last, S.C.dim) end
		end
	elseif S.tab == "Prompts" then
		for _, p in ipairs(d.prompts or {}) do
			row(string.format("'%s'%s on %s%s  · hold %.1fs · %s", p.action, p.object ~= "" and (" (" .. p.object .. ")") or "",
				p.owner, p.enabled and "" or " [off]", p.hold, S.V3(p.pos)), p.npc and S.C.good or nil, {
				{ "TP", function() S.TP(p.pos) end },
				{ "Use", function() S.UsePrompt(p.inst) end },
			})
		end
		for _, c in ipairs(d.clicks or {}) do
			row("click: " .. c.owner .. " · " .. S.V3(c.pos), S.C.warn, { { "TP", function() S.TP(c.pos) end } })
		end
	elseif S.tab == "NPCs" then
		for _, n in ipairs(d.npcs or {}) do
			row(n.name .. (n.prompt and ("  [" .. n.prompt .. "]") or "") .. "  · " .. S.V3(n.pos), n.prompt and S.C.good or S.C.dim,
				{ { "TP", function() S.TP(n.pos and (n.pos + Vector3.new(4, 0, 4))) end } })
		end
	elseif S.tab == "Screens" then
		for _, g in ipairs(d.gui or {}) do
			row(g.name .. (g.enabled and "" or "  [hidden]"), S.C.accent)
			if #g.buttons > 0 then row("    buttons: " .. table.concat(g.buttons, " | "), S.C.dim) end
			if #g.texts > 0 then row("    texts: " .. table.concat(g.texts, " | "), S.C.dim) end
		end
	elseif S.tab == "Stats" then
		for _, s in ipairs(d.stats or {}) do row(s.kind .. "  " .. s.name .. " = " .. s.value) end
	elseif S.tab == "Modules" then
		for _, m in ipairs(d.modules or {}) do row(m.path) end
	elseif S.tab == "Areas" then
		for _, a in ipairs(d.areas or {}) do
			row(a.name .. "  (" .. a.why .. ") · " .. S.V3(a.pos), nil, { { "TP", function() S.TP(a.pos) end } })
		end
	elseif S.tab == "Live" then
		if not S.live then row("Live log is off -- press 'Live log' below, then play. New things the game adds show here too.", S.C.dim) end
		for _, line in ipairs(S.newThings) do row("NEW  " .. line, S.C.warn) end
		for k = #S.log, math.max(1, #S.log - 119), -1 do
			local line = S.log[k]
			local col = string.find(line, " OUT ", 1, true) and S.C.accent or string.find(line, " IN ", 1, true) and S.C.good or nil
			row(line, col)
		end
	end
	if i > cap then row("… " .. (i - cap) .. " more -- use the filter, or Copy report for everything", S.C.dim) end
end

function S.Destroy()
	S.alive, S.live = false, false
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	table.clear(S.conns)
	if S.gui then pcall(function() S.gui:Destroy() end) end
end

-- ---------------------------------------------------------------------
-- GO
-- ---------------------------------------------------------------------
if not game:IsLoaded() then game.Loaded:Wait() end
task.wait(1)
S.gameName = S.GameName()
S.BuildUi()
S.Scan()
S.Refresh()
S.Toast(string.format("Scanned in %.1fs -- %d features found", S.data.took, #S.data.features))
print(string.format("[UniversalScanner] %s: %d remotes, %d prompts, %d NPCs, %d screens, %d features",
	S.gameName, #S.data.remotes, #S.data.prompts, #S.data.npcs, #S.data.gui, #S.data.features))

-- Refresh the Live tab while it is open (at most twice a second).
task.spawn(function()
	while S.alive do
		if S.dirty and S.tab == "Live" and not S.minimized then
			S.dirty = false
			pcall(S.Refresh)
		end
		task.wait(1)
	end
end)

return S
