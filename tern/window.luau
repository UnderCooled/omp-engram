-- Engram's widget: the observation count, the latest record's detail, then
-- the earlier records. The card's first row switches the scope between the
-- focused pane's project and every project; every record's row opens its
-- detail block beside the pane.

local BASE = (function()
	local url = tern.getenv("ENGRAM_URL")
	if url ~= nil and url ~= "" then
		return url
	end
	local port = tern.getenv("ENGRAM_PORT")
	if port ~= nil and port ~= "" then
		return "http://127.0.0.1:" .. port
	end
	return "http://127.0.0.1:7437"
end)()

local ENGRAM_BIN = (function()
	local bin = tern.getenv("ENGRAM_BIN")
	if bin ~= nil and bin ~= "" then
		return bin
	end
	return "engram"
end)()

-- Reads are open on the local server; only writes need the token.
local POLL_MS = 5000
local TIMEOUT_MS = 4000
-- How many records the card lists: the latest one, then the earlier ones.
local ROWS = 8
local TITLE_MAX = 110
local TEXT_MAX = 160

local mode = "project"
local focused = nil
local cwd = nil
local scope = nil
local scoped = false
local count = nil
local recent = {}
local failure = nil
-- Set when the directory's name is not a known project: the counts then read
-- every project until the pane moves.
local fallback = false

local view = { text = "", card = {} }

local function t(key, args)
	return tern.i18n.t(key, args)
end

local function one_line(value)
	return (string.gsub(value or "", "%s+", " "))
end

-- By code point, and the ellipsis counts: a card row caps at 200 characters,
-- and a row over it is left out entirely.
local function clip(value, max)
	local size = utf8.len(value)
	if size == nil or size <= max then
		return value
	end
	local cut = utf8.offset(value, max)
	return value:sub(1, (cut or #value + 1) - 1) .. "…"
end

local function escape(value)
	return (string.gsub(value or "", "[^%w%-%._~/:]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

-- The server resolves a directory to a project by its Git remote. `tern.fetch`
-- never answers a request carrying `cwd` — the server replies, the callback
-- does not — so the directory's own name stands in for the project: it is the
-- project in the common case, and an unknown name falls back to every project.
local BS = string.char(92)
local function project_of(path)
	return (string.match((string.gsub(path or "", BS, "/")), "[^/]+/?$"))
end

-- `created_at` is UTC, `2006-01-02 15:04:05.000000000`. Luau's `os.date` has no
-- UTC mode, so the zone offset comes from the epoch of local midnight in 1970:
-- standard time, which is exact where there is no DST and an hour early in a
-- DST zone's summer.
local ZONE_OFFSET = -os.time({ year = 1970, month = 1, day = 1, hour = 0, min = 0, sec = 0 })

local function epoch(value)
	local year, month, day, hour, minute =
		string.match(value or "", "^(%d%d%d%d)%-(%d%d)%-(%d%d)[ T](%d%d):(%d%d)")
	if year == nil then
		return nil
	end
	return os.time({
		year = tonumber(year),
		month = tonumber(month),
		day = tonumber(day),
		hour = tonumber(hour),
		min = tonumber(minute),
		sec = 0,
	}) + ZONE_OFFSET
end

local function stamp(value, pattern)
	local at = epoch(value)
	if at == nil then
		return value or ""
	end
	return os.date(pattern, at)
end

-- Relative under three days, the full date-time after that.
local function ago(value)
	local at = epoch(value)
	if at == nil then
		return ""
	end
	local diff = os.time() - at
	if diff < 60 then
		return t("time.just_now")
	end
	if diff < 3600 then
		return t("time.minutes", { count = math.floor(diff / 60) })
	end
	if diff < 86400 then
		return t("time.hours", { count = math.floor(diff / 3600) })
	end
	if diff <= 3 * 86400 then
		return t("time.days", { count = math.floor(diff / 86400) })
	end
	return stamp(value, "%Y-%m-%d %H:%M")
end

-- The saved content opens with a marker such as `**What**: `; the preview starts
-- at the sentence after it.
local function preview(value)
	-- The marker, its closing ** and any colon.
	return one_line((string.gsub(value or "", "^%s*%*%*.-%*%*:?%s*", "")))
end

-- What a record's row shows on its first line: the content's opening
-- sentence, else its title.
local function summary(obs)
	local body = preview(obs.content)
	if body ~= "" then
		return body
	end
	return one_line(obs.title)
end

-- The scope the counts are for: the focused pane's project, or every project
-- when the switch says so or no pane reports a directory.
local function params()
	if fallback or mode == "all" or cwd == nil or cwd == "" then
		return "all_projects=true"
	end
	return "project=" .. escape(project_of(cwd))
end

local function scope_label()
	if scoped and scope ~= nil then
		return scope
	end
	return t("card.all_projects")
end

-- One line: the label, then the time. Resting the pointer on it hides the
-- time, tints the row and shows the arrow that opens the detail block
-- (`tern.css` below). A card row has no tooltip field, so the row's `tone` —
-- which only reaches the element as `data-tone` — carries the tooltip text.
local function record_row(obs, label)
	return {
		id = "obs-" .. tostring(obs.id),
		label = clip(label, TITLE_MAX),
		text = ago(obs.created_at),
		tone = clip(one_line(obs.project) .. " · " .. stamp(obs.created_at, "%Y-%m-%d %H:%M"), 64),
		actions = { { id = "open", label = "↗" } },
	}
end

local function detail_fields(obs)
	local rows = {}
	local function add(label, value)
		value = one_line(value)
		if value == "" then
			return
		end
		rows[#rows + 1] = { label = label, text = clip(value, TEXT_MAX) }
	end
	add(t("card.project"), obs.project)
	add(t("card.type"), obs.type)
	add(t("card.saved"), stamp(obs.created_at, "%Y-%m-%d %H:%M"))
	local body = preview(obs.content)
	if body ~= "" then
		-- No label: the preview takes the row's whole width, three lines tall.
		rows[#rows + 1] = { id = "content", text = clip(body, 200) }
	end
	return rows
end

local function build()
	local bar = {}
	if failure ~= nil then
		bar[#bar + 1] = "off"
	elseif count ~= nil then
		bar[#bar + 1] = tostring(count)
	end
	if recent[1] ~= nil then
		bar[#bar + 1] = stamp(recent[1].created_at, "%m-%d %H:%M")
	end
	view.text = table.concat(bar, " · ")

	local card = {}
	-- Tern draws the head: the widget's icon and its name. The scope switch
	-- takes the first row, where the head's meta would sit.
	card[#card + 1] = {
		id = "scope",
		tabs = true,
		actions = {
			{ id = "project", label = t("scope.project"), selected = mode == "project" },
			{ id = "all", label = t("scope.all"), selected = mode == "all" },
		},
	}
	card[#card + 1] = {
		label = scope_label(),
		text = count == nil and "…" or t("card.count", { count = count }),
		-- The directory the counts are for, on hover: which project the
		-- switch resolved to is otherwise invisible.
		tone = clip(cwd ~= nil and cwd ~= "" and cwd or t("card.all_projects"), 64),
	}
	if failure ~= nil then
		card[#card + 1] = {
			id = "offline",
			label = t("card.offline"),
			text = clip(failure, TEXT_MAX),
			actions = { { id = "start", label = t("card.start") } },
		}
		view.card = card
		return
	end
	-- The latest record takes its title on the row, then its fields and its
	-- content below: the content is the detail, so the row does not repeat it.
	local latest = recent[1]
	if latest ~= nil then
		card[#card + 1] = record_row(latest, one_line(latest.title))
		for _, field in ipairs(detail_fields(latest)) do
			card[#card + 1] = field
		end
	end
	if #recent > 1 then
		card[#card + 1] = { heading = true, text = t("card.earlier") }
		for index = 2, #recent do
			local obs = recent[index]
			card[#card + 1] = record_row(obs, summary(obs))
		end
	end
	view.card = card
end

-- The block's one line of facts: project, type, scope, when it was saved.
local function meta_line(obs)
	local parts = {}
	local function add(value)
		value = one_line(value)
		if value ~= "" then
			parts[#parts + 1] = value
		end
	end
	add(obs.project)
	add(obs.type)
	add(obs.scope)
	add(stamp(obs.created_at, "%Y-%m-%d %H:%M"))
	return table.concat(parts, " · ")
end

local function open_detail(obs, cx)
	cx:new_block("engram.detail", { tern.json.encode({ obs = obs, meta = meta_line(obs) }) }, "beside")
end

local function fetch_json(path, on_ok, on_fail)
	tern.fetch(BASE .. path, { timeout_ms = TIMEOUT_MS }, function(result)
		if result.error ~= nil then
			on_fail(result.error)
			return
		end
		if result.status < 200 or result.status >= 300 then
			on_fail("HTTP " .. tostring(result.status))
			return
		end
		local ok, decoded = pcall(tern.json.decode, result.body)
		if not ok then
			on_fail("bad JSON from " .. path)
			return
		end
		on_ok(decoded)
	end)
end

-- `tern.chrome.widget`'s render is a pure formatter, so the poll feeds these
-- upvalues and `tern.chrome.refresh` re-runs the formatter on the next frame.
-- Each request rebuilds on its own: the two answers arrive in either order,
-- and a rebuild is cheap, so no coordination between them is needed.
local function poll()
	local query = params()
	local project_scoped = query ~= "all_projects=true"
	local function done()
		build()
		tern.chrome.refresh()
	end
	local function fail()
		if project_scoped and not fallback then
			-- The directory's name is not a known project: read every project.
			fallback = true
			poll()
			return
		end
		failure = "server unreachable"
		done()
	end
	fetch_json("/stats?" .. query, function(stats)
		count = stats.total_observations
		scope = project_scoped and stats.projects and stats.projects[1] or nil
		scoped = project_scoped
		failure = nil
		done()
	end, fail)
	fetch_json("/observations/recent?limit=" .. ROWS .. "&" .. query, function(list)
		recent = type(list) == "table" and list or {}
		failure = nil
		done()
	end, fail)
end

-- `engram run -d` starts the detached daemon and returns once it answers.
local function start_server()
	local ok = pcall(tern.process.spawn, { ENGRAM_BIN, "run", "-d" }, {
		exit = function()
			tern.timer(600, poll)
		end,
	})
	if not ok then
		failure = "could not start " .. ENGRAM_BIN
		build()
		tern.chrome.refresh()
		return
	end
	tern.timer(1500, poll)
	tern.timer(4000, poll)
end

-- A record's row is a two-column grid: the summary and the time stacked in
-- the first, the arrow that opens the detail block spanning both in the
-- second. Resting the pointer on it tints the row, hides the time and shows
-- the arrow; the row's `data-tone` — the project and the full time — takes
-- the time's place.
tern.css("card", [[
.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"] {
	display: grid;
	grid-template-columns: 1fr auto;
	grid-template-rows: auto auto;
	align-items: center;
	column-gap: 8px;
	/* A record reads as its own card: a wash over the glass, a hairline ring
	   and a corner radius. `--fill-3` is Tern's "hovered control" wash, the
	   first step that reads against the card's own glass. The margin matches
	   the column gap, so the rhythm stays even. */
	margin: 8px 0;
	padding: 4px 8px;
	border-radius: 6px;
	background: var(--fill-3);
	box-shadow: var(--card-shadow);
	line-height: 16px;
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"] .wgc-k {
	grid-column: 1;
	grid-row: 1;
	/* Tern caps a plugin row's label at 45% of the row; the summary takes
	   the whole column. */
	max-width: none;
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"] .wgc-plugin-v {
	grid-column: 1;
	grid-row: 2;
	text-align: left;
	font-size: 11px;
	line-height: 14px;
	color: var(--t4);
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"]:hover {
	background: var(--fill-4);
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"]:hover .wgc-plugin-v {
	display: none;
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"]:hover::after {
	content: attr(data-tone);
	grid-column: 1;
	grid-row: 2;
	color: var(--t4);
	font-size: 11px;
	line-height: 14px;
	white-space: nowrap;
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id^="obs-"] .wgc-plugin-act {
	grid-column: 2;
	grid-row: 1 / span 2;
	align-self: center;
}

/* The latest record's preview wears the same card as the entries. */
.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id="content"] {
	margin: 8px 0;
	padding: 4px 8px;
	border-radius: 6px;
	background: var(--fill-3);
	box-shadow: var(--card-shadow);
}

.wgc[data-widget="engram/engram"] .wgc-plugin-row[data-id="content"] .wgc-plugin-v {
	white-space: normal;
	max-height: 66px;
	overflow-y: hidden;
}
]])

local function tick()
	poll()
	tern.timer(POLL_MS, tick)
end

tern.chrome.widget("engram", {
	name = "Engram",
	description = "Observations in Engram, the latest record's detail, then the earlier ones.",
	icon = "brain",
	render = function(pane)
		-- The focused pane's directory scopes the counts. The formatter cannot
		-- schedule work, so the `focus` and `cwd` handlers below re-poll.
		focused = pane and pane.pane or focused
		if pane ~= nil and pane.cwd ~= nil and pane.cwd ~= "" then
			cwd = pane.cwd
			fallback = false
		end
		if count == nil then
			if failure ~= nil then
				return { text = "off", icon = "brain", tone = "error", title = "Engram: " .. failure }
			end
			return { text = "…", icon = "brain", tone = "muted", title = "Engram: waiting for the first poll" }
		end
		return {
			text = view.text,
			icon = "brain",
			tone = "accent",
			title = "Engram · " .. count .. " observations",
			card = view.card,
		}
	end,
})

-- A row's button: `{ widget, row, act }`. The scope switch's row is `scope`,
-- a record's row is `obs-<id>`.
tern.on("widget_action", function(ev, cx)
	if ev.widget ~= "engram" then
		return false
	end
	if ev.row == "scope" and (ev.act == "project" or ev.act == "all") then
		if mode ~= ev.act then
			mode = ev.act
			-- The tab follows the click at once; the counts arrive with the poll.
			build()
			tern.chrome.refresh()
			poll()
		end
		return true
	end
	if ev.act == "start" then
		start_server()
		return true
	end
	if ev.act == "open" then
		local id = tonumber(string.match(ev.row or "", "^obs%-(%d+)$"))
		for _, obs in ipairs(recent) do
			if obs.id == id then
				open_detail(obs, cx)
				return true
			end
		end
	end
	return false
end)

-- The pane whose directory scopes the counts changed. `focus` carries no
-- directory: the next frame's render reports it, and the tick below covers
-- the gap. `cwd` carries the new path, so it polls at once. A timer here
-- would not fire — a `widget_action` handler's timer never ran.
tern.on("focus", function(ev)
	focused = ev.pane
	poll()
end)

tern.on("cwd", function(ev)
	if ev.pane == focused then
		cwd = ev.path
		fallback = false
		poll()
	end
end)

-- The first frame reports the focused pane's directory, which scopes the
-- counts; polling before it would read every project.
tern.timer(300, tick)
