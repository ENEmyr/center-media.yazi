-- Tests for the image centering in main.lua, run outside Yazi:
--
--     lua tests/center.lua
--
-- A stub of `ya.image_show()` sizes images the way Yazi 26.9.1 does: it fits
-- the cached image into the rect at Yazi's cell size and returns the cells that
-- takes. On iTerm2 with a Retina display, Yazi's cell size is in points while
-- the image shows one image pixel to one screen pixel, at half that size.

local here = arg[0]:match("^(.*)/[^/]*$") or "."
local root = here .. "/../"

local failed = 0
local function check(name, ok)
	print((ok and "ok   " or "FAIL ") .. name)
	failed = failed + (ok and 0 or 1)
end

local IMAGE = { w = 600, h = 310 } -- the cached image, in pixels
local RECT = { x = 0, y = 0, w = 90, h = 40 }

-- Runs one peek of a fresh copy of main.lua. `env` holds the environment
-- variables, `os_name` what `ya.target_os()` returns, `cell` Yazi's cell size
-- and `winsize` what perl prints. Returns the rects drawn at, what the
-- previewer was told, the commands started and the widgets that reached Yazi.
local function peek(env, os_name, cell, winsize)
	local state, draws, commands, sent = { mediainfo_found = true }, {}, {}, {}
	ya = {
		sync = function(f)
			return function(...)
				return f(state, ...)
			end
		end,
		dbg = function() end,
		target_os = function()
			return os_name
		end,
		file_cache = function()
			return "cache"
		end,
		image_info = function()
			return IMAGE
		end,
		preview_widget = function(_, widgets)
			for _, w in ipairs(widgets) do
				sent[#sent + 1] = w
			end
		end,
		image_show = function(_, rect)
			draws[#draws + 1] = rect
			local s = math.min(1, rect.w * cell.x / IMAGE.w, rect.h * cell.y / IMAGE.h)
			return { x = rect.x, y = rect.y, w = math.ceil(IMAGE.w * s / cell.x), h = math.ceil(IMAGE.h * s / cell.y) }
		end,
	}
	rt = {
		preview = { max_width = 600, max_height = 900 },
		term = { cell_size = function()
			return cell.x, cell.y
		end },
	}
	local function widget(kind, r)
		return { kind = kind, r = r, area = function(self, a)
			if not a then
				return self.r
			end
			self.r = a
		end }
	end
	ui = {
		Rect = function(r)
			return { x = r.x, y = r.y, w = r.w, h = r.h }
		end,
		Clear = function(r)
			return widget("clear", r)
		end,
		Text = function(s)
			local t = widget("text")
			t.text = s
			return t
		end,
	}
	Command = function(name)
		commands[#commands + 1] = name
		return {
			arg = function(self)
				return self
			end,
			output = function()
				return { status = { success = true }, stdout = winsize }
			end,
		}
	end
	os.getenv = function(k)
		return env[k]
	end
	local told
	-- Like the bundled previewer: clear the last metadata, then draw the image.
	package.loaded[".mediainfo"] = { peek = function(_, job)
		ya.preview_widget(job, { ui.Clear({ x = 0, y = 30, w = 90, h = 10 }), ui.Clear(RECT) })
		told = { ya.image_show("cache", RECT) }
	end }
	local main = dofile(root .. "main.lua")
	main:peek({ args = {}, file = { url = "a.jpg" }, area = RECT })
	return draws, told, commands, sent
end

-- Any terminal but iTerm2: the centering is unchanged.
local draws, told, commands, sent = peek({ TERM_PROGRAM = "WezTerm" }, "linux", { x = 14, y = 28 }, "")
local last = draws[#draws]
check("elsewhere the image is drawn 43x12 at 23,14", last.x == 23 and last.y == 14 and told[1].h == 14 + 12)
check("elsewhere no command is started", #commands == 0)
check("elsewhere the clears reach Yazi as they are", sent[1].kind == "clear" and sent[2].kind == "clear")

-- iTerm2 on another system, as over ssh: LC_TERMINAL comes along.
draws, told, commands = peek({ LC_TERMINAL = "iTerm2" }, "linux", { x = 14, y = 28 }, "")
last = draws[#draws]
check("iTerm2 over ssh centers as elsewhere", last.x == 23 and last.y == 14 and told[1].h == 14 + 12)
check("iTerm2 over ssh starts no command", #commands == 0)

-- iTerm2 on a Retina Mac: Yazi's cells are 7x14 points, the screen's 14 pixels wide.
draws, told, commands, sent = peek({ TERM_PROGRAM = "iTerm.app" }, "macos", { x = 7, y = 14 }, "242 3388")
last = draws[#draws]
local yazi = ya.image_show("cache", last) -- what Yazi drew at that rect
local shown = { w = math.ceil(yazi.w / 2), h = math.ceil(yazi.h / 2) }
check("on a Retina Mac the width is read once", #commands == 1 and commands[1] == "perl")
check("on a Retina Mac the shown image is centered left to right", math.abs(last.x - (RECT.w - shown.w) // 2) <= 1)
check("on a Retina Mac the shown image is centered top to bottom", math.abs(last.y - (RECT.h - shown.h) // 2) <= 1)
check("on a Retina Mac the rect still holds the image in Yazi's cells", last.w >= yazi.w and last.h >= yazi.h)
check("on a Retina Mac the metadata starts right under the shown image", told[1].h == (last.y - RECT.y) + shown.h)
local blank = sent[1]
check("on a Retina Mac the last metadata is blanked with spaces, not cleared",
	blank.kind == "text" and blank.r.y == 30 and blank.text == string.rep(string.rep(" ", 90), 10, "\n"))
check("on a Retina Mac a clear of the whole pane stays", sent[2].kind == "clear")

-- iTerm2 without Retina: the screen's cells are Yazi's.
draws, told = peek({ TERM_PROGRAM = "iTerm.app" }, "macos", { x = 14, y = 28 }, "242 3388")
last = draws[#draws]
check("iTerm2 without Retina centers as elsewhere", last.x == 23 and last.y == 14 and told[1].h == 14 + 12)

print(failed == 0 and "all passed" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
