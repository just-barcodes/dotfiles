require("lazy").setup({
	spec = { { import = "plugins" } },
	ui = {
		-- If you are using a Nerd Font: set icons to an empty table which will use the
		-- default lazy.nvim defined Nerd Font icons, otherwise define a unicode icons table
		icons = vim.g.have_nerd_font and {} or {
			cmd = "⌘",
			config = "🛠",
			event = "📅",
			ft = "📂",
			init = "⚙",
			keys = "🗝",
			plugin = "🔌",
			runtime = "💻",
			require = "🌙",
			source = "📄",
			start = "🚀",
			task = "📌",
			lazy = "💤 ",
		},
	},
	-- Keep the lockfile in the chezmoi source so plugin versions are tracked in
	-- git (the deployed copy is in .chezmoiignore). Falls back to the default
	-- location where the source dir does not exist.
	lockfile = (function()
		local src = vim.fn.expand("~/.local/share/chezmoi/dot_config/nvim")
		return (vim.fn.isdirectory(src) == 1 and src or vim.fn.stdpath("config")) .. "/lazy-lock.json"
	end)(),
})

-- vim: ts=2 sts=2 sw=2 et
