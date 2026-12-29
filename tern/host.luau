-- Engram's detail block: one observation's title, its facts, then its Markdown.
--
-- The window half opens it beside the focused pane (`cx:new_block(..., "beside")`),
-- so the record reads in a split rather than a popover.

local ui = tern.ui

tern.block.define("detail", {
	init = function(_cx, args, saved)
		local payload = saved
		if payload == nil and args[1] ~= nil then
			local ok, decoded = pcall(tern.json.decode, args[1])
			if ok then
				payload = decoded
			end
		end
		return { payload = payload }
	end,
	title = function(state)
		local obs = state.payload and state.payload.obs
		return obs and obs.title or "Engram"
	end,
	view = function(state, _cx)
		local payload = state.payload
		local obs = payload and payload.obs
		if obs == nil then
			return { main = ui.col({ ui.text("Engram: the record is gone") }) }
		end
		return {
			main = ui.col({
				ui.text(obs.title or ""),
				ui.text({ ui.span(payload.meta or "", "muted") }),
				ui.md(obs.content or ""),
			}),
		}
	end,
	save = function(state)
		return state.payload
	end,
})
