-- Colorscheme + statusline
-- Shows the markdown browser preview (<leader>mb) while it runs, with its port.
local function preview_status()
	local ok, lp = pcall(require, "livepreview")
	if ok and lp.is_running() then
		return "preview :" .. require("livepreview.config").config.port
	end
	return ""
end

-- Unreviewed hunks left in this file, in review mode (<leader>gr / <leader>gh).
-- In the statusline rather than echoed on gy, which made the cursor flicker.
local function review_status()
	local n = vim.b.review_hunks
	if not vim.g.review_mode or not n then
		return ""
	end
	return n == 0 and "✓ reviewed" or ("%d to review"):format(n)
end

require("lualine").setup({
	options = { theme = "gruvbox-material" },
	sections = { lualine_x = { review_status, preview_status, "encoding", "fileformat", "filetype" } },
})
vim.cmd("colorscheme gruvbox-material")

-- Nvim-tree
require("nvim-tree").setup({
	hijack_directories = { enable = true, auto_open = false },
	view = { width = { min = 30, max = 80 } },
})
vim.keymap.set("n", "<S-M-l>", ":NvimTreeFindFile<CR>")

-- Oil (filesystem editing)
require("oil").setup({ view_options = { show_hidden = true } })
vim.keymap.set("n", "-", "<CMD>Oil<CR>")

-- Toggleterm
require("toggleterm").setup({
	size = 20,
	open_mapping = [[<C-\>]],
	hide_numbers = true,
	shade_terminals = true,
	shading_factor = 1,
	start_in_insert = true,
	insert_mappings = true,
	persist_size = true,
	direction = "float",
	close_on_exit = true,
	shell = vim.fn.has("win32") == 1 and "pwsh.exe" or vim.o.shell,
})
