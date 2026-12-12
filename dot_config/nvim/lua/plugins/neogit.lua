return {
	"NeogitOrg/neogit",
	dependencies = { "sindrets/diffview.nvim", "folke/snacks.nvim" },
	cmd = "Neogit",
	opts = {
		integrations = { diffview = true, snacks = true },
		graph_style = "unicode",
		process_spinner = true,
		-- Only surface the command console when something actually failed.
		auto_show_console_on = "error",
		-- Status defaults to its own tab; "auto" keeps the other views beside
		-- it instead of stacking more tabs on top.
		commit_editor = { kind = "auto", staged_diff_split_kind = "vsplit" },
		commit_view = { kind = "auto" },
		log_view = { kind = "auto" },
		reflog_view = { kind = "auto" },
		stash = { kind = "auto" },
		refs_view = { kind = "auto" },
		popup = { kind = "split", show_title = true },
		status = { recent_commit_count = 30 },
		-- Neogit hides "Recent Commits" whenever an unmerged section is on
		-- screen, so having unpushed work costs you the whole history. Hide the
		-- unmerged sections instead: "Recent Commits" then lists everything and
		-- the unpushed commits get tinted below.
		sections = {
			recent = { folded = false },
			unmerged_upstream = { hidden = true },
			unmerged_pushRemote = { hidden = true },
		},
	},
	config = function(_, opts)
		require("neogit").setup(opts)

		-- A colorscheme switch clears custom highlights, so they are applied
		-- once now and again on every ColorScheme event.
		local function apply_highlights()
			-- NeogitGraphOrange resolves to the same violet as the author margin
			-- and the neogit palette has no colour that is not already used by the
			-- hash, branch, remote or tag. Statement is the theme's yellow accent
			-- and is unused in the status buffer.
			vim.api.nvim_set_hl(0, "NeogitUnmergedCommit", { link = "Statement" })

			-- Neogit paints a staged change exactly like an unstaged one and leaves
			-- untracked files uncoloured entirely. Recolour every file entry so the
			-- hue says what git did to the file and the weight says which section it
			-- is in: untracked and unstaged blend towards the background, staged uses
			-- the bright variant in bold.
			local palette = _G.selenized.colors

			local function muted(hex)
				local fg, bg = tonumber(hex:sub(2), 16), tonumber(palette.bg_0:sub(2), 16)
				local function channel(shift)
					local f, b = math.floor(fg / shift) % 256, math.floor(bg / shift) % 256
					return math.floor(f * 0.6 + b * 0.4 + 0.5)
				end
				return ("#%02x%02x%02x"):format(channel(65536), channel(256), channel(1))
			end

			-- Keyed by the git status letter neogit builds the group name from
			-- ("?" becomes "Untracked"); the two-letter codes are the unmerged states.
			local modes = {
				Untracked = "green",
				N = "green",
				A = "green",
				M = "blue",
				D = "red",
				R = "violet",
				C = "cyan",
				U = "orange",
				T = "orange",
			}
			for _, mode in ipairs({ "DD", "UU", "AA", "DU", "UD", "AU", "UA" }) do
				modes[mode] = "yellow"
			end

			for _, section in ipairs({ "untracked", "unstaged", "staged" }) do
				local staged = section == "staged"
				for mode, color in pairs(modes) do
					vim.api.nvim_set_hl(0, ("NeogitChange%s%s"):format(mode, section), {
						fg = staged and palette["br_" .. color] or muted(palette[color]),
						bold = staged,
					})
				end
			end
		end
		apply_highlights()
		vim.api.nvim_create_autocmd("ColorScheme", { callback = apply_highlights })

		-- Tint the commits that are not yet on the upstream/push remote. Neogit
		-- renders every commit the same way, so the highlight has to be applied
		-- after each render, keyed off the oids in the repo state.
		local unmerged_ns = vim.api.nvim_create_namespace("neogit-unmerged-commits")

		local function highlight_unmerged()
			local instance = require("neogit.buffers.status").instance()
			if not (instance and instance.buffer and instance.buffer.ui) then
				return
			end

			local handle = instance.buffer.handle
			vim.api.nvim_buf_clear_namespace(handle, unmerged_ns, 0, -1)

			local ui = instance.buffer.ui
			local repo = require("neogit.lib.git").repo.state
			for _, source in ipairs({ repo.upstream.unmerged.items, repo.pushRemote.unmerged.items }) do
				for _, commit in ipairs(source) do
					local item = ui:find_component_by_oid(commit.oid)
					if item and item.first then
						vim.api.nvim_buf_set_extmark(handle, unmerged_ns, item.first - 1, 0, {
							line_hl_group = "NeogitUnmergedCommit",
						})
					end
				end
			end
		end

		vim.api.nvim_create_autocmd("User", {
			pattern = "NeogitStatusRefreshed",
			group = vim.api.nvim_create_augroup("neogit-unmerged-commits", { clear = true }),
			callback = vim.schedule_wrap(highlight_unmerged),
		})

		-- Neogit has no live preview pane: its "PeekFile" mapping is listed in
		-- the defaults but never wired up in the status buffer, and diffs are
		-- meant to be expanded inline instead. This shows the diff of the file
		-- under the cursor in a split on the right, lazygit style.
		local preview = { win = nil, buf = nil, last = nil }

		local function close()
			if preview.win and vim.api.nvim_win_is_valid(preview.win) then
				vim.api.nvim_win_close(preview.win, true)
			end
			preview.win, preview.last = nil, nil
		end

		local function show(lines, title)
			if not (preview.buf and vim.api.nvim_buf_is_valid(preview.buf)) then
				preview.buf = vim.api.nvim_create_buf(false, true)
				vim.bo[preview.buf].bufhidden = "hide"
				vim.bo[preview.buf].filetype = "diff"
			end

			if not (preview.win and vim.api.nvim_win_is_valid(preview.win)) then
				local status_win = vim.api.nvim_get_current_win()
				vim.cmd("noautocmd vertical rightbelow split")
				preview.win = vim.api.nvim_get_current_win()
				vim.api.nvim_win_set_buf(preview.win, preview.buf)
				vim.wo[preview.win].number = false
				vim.wo[preview.win].relativenumber = false
				vim.wo[preview.win].winfixwidth = true
				vim.api.nvim_set_current_win(status_win)
			end

			vim.bo[preview.buf].modifiable = true
			vim.api.nvim_buf_set_lines(preview.buf, 0, -1, false, lines)
			vim.bo[preview.buf].modifiable = false
			vim.wo[preview.win].winbar = title or ""
		end

		-- The commit/log/... views open as a vsplit next to the status window,
		-- which would leave three panes side by side. The preview is dropped when
		-- one of them opens and stays closed while any of them is still visible.
		local views = {
			"NeogitCommitView",
			"NeogitCommitSelectView",
			"NeogitDiffView",
			"NeogitLogView",
			"NeogitReflogView",
			"NeogitRefsView",
			"NeogitStashView",
		}

		local function view_open()
			for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
				if vim.tbl_contains(views, vim.bo[vim.api.nvim_win_get_buf(win)].filetype) then
					return true
				end
			end
			return false
		end

		local function update()
			local instance = require("neogit.buffers.status").instance()
			if not (instance and instance.buffer and instance.buffer.ui) or view_open() then
				return
			end

			local item = instance.buffer.ui:get_item_under_cursor()
			-- Section headers and commit entries have no diff; keep whatever
			-- was last shown rather than flickering the split empty.
			if not (item and item.absolute_path) then
				return
			end
			if item.name == preview.last and preview.win and vim.api.nvim_win_is_valid(preview.win) then
				return
			end

			-- Reading item.diff runs Neogit's lazy loader, which caches the
			-- result on the item. Neogit takes a cached diff to mean the file is
			-- expanded inline and reads hunk buffer positions off it, so put the
			-- item back the way it was or <CR> on the file errors out.
			local expanded = rawget(item, "diff") ~= nil
			local diff = item.diff
			if not expanded then
				rawset(item, "diff", nil)
			end
			if not (diff and #diff.lines > 0) then
				return
			end

			preview.last = item.name
			show(diff.lines, item.name)
		end

		vim.api.nvim_create_autocmd("FileType", {
			pattern = "NeogitStatus",
			group = vim.api.nvim_create_augroup("neogit-diff-preview", { clear = true }),
			callback = function(ev)
				vim.api.nvim_create_autocmd("CursorMoved", {
					buffer = ev.buf,
					callback = update,
				})
				vim.api.nvim_create_autocmd({ "BufWipeout", "BufHidden" }, {
					buffer = ev.buf,
					callback = close,
				})
			end,
		})

		vim.api.nvim_create_autocmd("FileType", {
			pattern = views,
			group = vim.api.nvim_create_augroup("neogit-diff-preview-close", { clear = true }),
			callback = close,
		})
	end,
	keys = {
		{ "<leader>gg", "<cmd>Neogit<CR>", desc = "[G]it Neo[G]it" },
	},
}
