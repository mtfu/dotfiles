-- Telescope
local telescope = require("telescope")
local builtin = require("telescope.builtin")
local actions = require("telescope.actions")

telescope.setup({
	defaults = {
		mappings = {
			i = {
				["<C-j>"] = actions.move_selection_next,
				["<C-k>"] = actions.move_selection_previous,
			},
			n = {
				["<C-j>"] = actions.move_selection_next,
				["<C-k>"] = actions.move_selection_previous,
			},
		},
		file_ignore_patterns = { "node_modules", "yarn.lock" },
	},
	pickers = {
		live_grep = {
			additional_args = function(_)
				return { "--hidden", "--glob", "!**/.git/*" }
			end,
		},
		grep_string = {
			additional_args = function(_)
				return { "--hidden", "--glob", "!**/.git/*" }
			end,
		},
		find_files = {
			find_command = { "fd", "--type", "f", "--color=never", "--hidden", "--follow", "-E", ".git/*" },
		},
	},
})
telescope.load_extension("lazygit")

vim.keymap.set("n", "<c-p>", builtin.find_files, {})
vim.keymap.set("n", "<leader>hh", builtin.oldfiles, {})
vim.keymap.set("n", "<leader>hr", function()
	builtin.oldfiles({ only_cwd = true })
end, { desc = "Recent files in this repo" })
vim.keymap.set("n", "<leader>fg", builtin.live_grep, {})
vim.keymap.set("n", "<leader>ff", builtin.grep_string, {})
vim.keymap.set("n", "<leader>fb", builtin.buffers, {})
vim.keymap.set("n", "<leader>fh", builtin.help_tags, {})
vim.keymap.set("n", "<leader>fr", builtin.registers, {})
vim.keymap.set("n", "<leader>fs", builtin.lsp_dynamic_workspace_symbols, {})
vim.keymap.set("n", "<leader>fc", function()
	builtin.lsp_dynamic_workspace_symbols({ symbols = "class" })
end, {})

-- Treesitter. nvim-treesitter's main branch has no ensure_installed or highlight
-- option: install() fetches missing parsers (async) and highlighting is started per buffer.
local ts_parsers = { "yaml", "json", "javascript", "typescript", "tsx", "html", "lua", "c_sharp", "terraform", "hcl", "markdown", "markdown_inline" }
-- Compile parsers with zig (setupCorePrograms.ps1) instead of MSVC. Without the defaults
-- the cc crate passes --target=x86_64-pc-windows-msvc, which zig rejects.
if vim.fn.has("win32") == 1 and vim.env.CC == nil and vim.fn.executable("zig") == 1 then
	vim.env.CC = "zig cc"
	vim.env.CRATE_CC_NO_DEFAULTS = "1"
end
require("nvim-treesitter").install(ts_parsers)
vim.api.nvim_create_autocmd("FileType", {
	callback = function(args)
		if vim.list_contains(ts_parsers, vim.treesitter.language.get_lang(args.match)) then
			pcall(vim.treesitter.start, args.buf)
		end
	end,
})

-- Treesitter textobjects
-- The main branch only takes options in setup(); keymaps are set by hand.
require("nvim-treesitter-textobjects").setup({ select = { lookahead = true } })
for lhs, query in pairs({
	af = "@function.outer",
	["if"] = "@function.inner",
	aa = "@parameter.outer",
	ia = "@parameter.inner",
}) do
	vim.keymap.set({ "x", "o" }, lhs, function()
		require("nvim-treesitter-textobjects.select").select_textobject(query, "textobjects")
	end)
end
vim.keymap.set({ "n", "x", "o" }, "]]", function()
	require("nvim-treesitter-textobjects.move").goto_next_start("@function.outer", "textobjects")
end)
vim.keymap.set({ "n", "x", "o" }, "[[", function()
	require("nvim-treesitter-textobjects.move").goto_previous_start("@function.outer", "textobjects")
end)

-- Pairs & autotag
require("nvim-autopairs").setup()
require("nvim-ts-autotag").setup()

-- Markdown: render headings, lists, tables and code blocks in the buffer itself.
-- Off by default: notes are read in Obsidian, edited here. <leader>mm turns it on for all buffers.
require("render-markdown").setup({
	enabled = false,
	completions = { lsp = { enabled = true } },
})

vim.keymap.set("n", "<leader>mm", "<cmd>RenderMarkdown toggle<CR>", { desc = "Markdown: toggle rendering" })

-- Browser preview, for what extmarks physically cannot draw: mermaid diagrams,
-- KaTeX, exact table/image layout. Pure Lua, no Node or Deno runtime to rot.
-- Scroll stays synced, so this is the Rider split-preview flow with the browser
-- as the read-only pane and nvim still the editor.
require("livepreview.config").set({
	port = 5500,
	browser = "default",
	dynamic_root = false,
	sync_scroll = true,
	picker = "telescope",
})

-- live-preview checks the port by starting PowerShell (profile included) on
-- every start, which froze nvim for seconds with no feedback, and on a busy
-- port it opened the browser against the other server anyway (404). Check the
-- port here instead, in about a millisecond, and take the next free one.
require("livepreview.utils").processes_listening_on_port = function()
	return {}
end

local function free_port(from)
	for port = from, from + 20 do
		local tcp = vim.uv.new_tcp()
		-- On Windows libuv reports a bind conflict only at listen.
		local ok = tcp:bind("127.0.0.1", port) and tcp:listen(1, function() end)
		tcp:close()
		if ok == 0 then
			return port
		end
	end
end

-- Also run by the PowerShell `mb` function in a headless nvim.
local function preview_start()
	local port = free_port(5500)
	if not port then
		return vim.notify("Markdown preview: no free port in 5500-5520", vim.log.levels.ERROR)
	end
	require("livepreview.config").set({ port = port })
	vim.notify(("Markdown preview on port %d, opening browser…"):format(port))
	vim.cmd("LivePreview start")
end
vim.api.nvim_create_user_command("MarkdownPreview", preview_start, { desc = "Markdown: preview on a free port" })

vim.keymap.set("n", "<leader>mb", function()
	local lp = require("livepreview")
	if lp.is_running() then
		lp.close()
		return vim.notify("Markdown preview stopped")
	end
	preview_start()
end, { desc = "Markdown: toggle browser preview" })
vim.keymap.set("n", "<leader>mq", "<cmd>LivePreview close<CR>", { desc = "Markdown: stop browser preview" })

-- Same as Alt+T (Tasks: toggle done) in Obsidian: tick adds the done date, untick removes it.
local function toggle_task()
	local line = vim.api.nvim_get_current_line()
	local new, n = line:gsub("^(%s*[-*+] )%[ %]", "%1[x]", 1)
	if n == 1 then
		new = new:gsub("%s+$", "") .. " ✅ " .. os.date("%Y-%m-%d")
	else
		new, n = line:gsub("^(%s*[-*+] )%[[xX]%]", "%1[ ]", 1)
		new = new:gsub("%s*✅ %d%d%d%d%-%d%d%-%d%d", "")
	end
	if n == 1 then
		vim.api.nvim_set_current_line(new)
	end
end

-- Reading prose wants soft wrap on word boundaries; code defaults do not.
vim.api.nvim_create_autocmd("FileType", {
	pattern = { "markdown" },
	callback = function(args)
		vim.opt_local.wrap = true
		vim.opt_local.linebreak = true
		vim.opt_local.breakindent = true
		-- Enter/o on a list or task line continues it; Ctrl-U clears an unwanted marker.
		vim.opt_local.comments = { "b:- [ ]", "b:-" }
		vim.opt_local.formatoptions:append("ro")
		vim.keymap.set({ "n", "i" }, "<M-t>", toggle_task, { buffer = args.buf, desc = "Markdown: toggle task done" })
	end,
})

-- The git index is the ledger: unstaged means unreviewed. <leader>gr lists
-- every file still carrying unreviewed changes, gy stages a hunk once
-- you have read it, and re-running <leader>gr shows a shorter list. `git diff`
-- only lists tracked files, so brand new ones are collected separately.
local function unreviewed()
	local function git(args)
		local res = vim.system(vim.list_extend({ "git" }, args), { text = true }):wait()
		return res.code == 0 and vim.split(res.stdout or "", "\n", { trimempty = true }) or {}
	end

	local root = git({ "rev-parse", "--show-toplevel" })[1]
	if not root then
		return nil
	end

	local items = {}
	local function add(paths, label)
		for _, p in ipairs(paths) do
			table.insert(items, { filename = root .. "/" .. p, lnum = 1, col = 1, text = label })
		end
	end
	add(git({ "-C", root, "diff", "--name-only", "--diff-filter=d" }), "changed")
	add(git({ "-C", root, "ls-files", "--others", "--exclude-standard" }), "new file")
	-- A deleted file has no buffer to jump to, so it is listed as text only.
	-- Read and accept it in lazygit.
	for _, p in ipairs(git({ "-C", root, "diff", "--name-only", "--diff-filter=D" })) do
		table.insert(items, { text = "deleted: " .. p })
	end
	return items
end

-- Review mode: a PR-style view in place. Signs, line colour, changed words and
-- removed lines as red virtual lines, all together, and they stay put as you
-- move. Off while coding so the screen stays clean; <leader>gr turns it on.
-- It already draws removed lines, so goto_hunk doesn't preview them again.
local review_mode = false

local function set_review_mode(on)
	local gs = require("gitsigns")
	review_mode = on
	-- The statusline counts unreviewed hunks while this is on.
	vim.g.review_mode = on
	if on then
		require("gitsigns.actions.preview").clear_preview_inline(vim.api.nvim_get_current_buf())
	end
	gs.toggle_signs(on)
	gs.toggle_linehl(on)
	gs.toggle_word_diff(on)
	gs.toggle_deleted(on)
end

-- ]q in the review list; defined with the list below.
local review_next

-- Both calls are async: preview only once the cursor has landed, or it renders
-- at the old hunk and the move's CursorMoved clears it.
-- In diff mode (difftool, mergetool) it is vim's own ]c / [c, which the map shadows.
local function goto_hunk(dir)
	if vim.wo.diff and dir ~= "first" then
		vim.cmd.normal({ vim.v.count1 .. (dir == "prev" and "[c" or "]c"), bang = true })
		return
	end
	local gs = require("gitsigns")
	-- A finished file has left the review list, so ]c carries on to the next file in it.
	if dir == "next" and vim.b.review_dropped and #(gs.get_hunks() or {}) == 0 then
		local qf = vim.fn.getqflist({ title = 0, size = 0 })
		if vim.startswith(qf.title, "Unreviewed") and qf.size > 0 then
			return review_next()
		end
	end
	gs.nav_hunk(dir, { target = "unstaged" }, function()
		-- gitsigns lands [c on the previous hunk's last line; move to its first so it reads top-down like ]c.
		if dir == "prev" then
			local line = vim.fn.line(".")
			for _, h in ipairs(gs.get_hunks() or {}) do
				local first = math.max(h.added.start, 1)
				if line >= first and line <= first + math.max(h.added.count, 1) - 1 then
					vim.api.nvim_win_set_cursor(0, { first, 0 })
					vim.cmd("normal! ^")
					break
				end
			end
		end
		if not review_mode then
			gs.preview_hunk_inline()
		end
	end)
end

-- PR-style colours: new code green, removed code red, changed words a stronger
-- shade of the same. The defaults link word diff to TermCursor (reverse video),
-- which is unreadable on top of line colour.
local function review_highlights()
	local hl = function(name, val)
		vim.api.nvim_set_hl(0, name, val)
	end
	hl("GitSignsAddLn", { bg = "#2f3a1e" })
	hl("GitSignsChangeLn", { link = "GitSignsAddLn" })
	hl("GitSignsDeleteVirtLn", { bg = "#3d1f1e" })
	hl("GitSignsVirtLnum", { fg = "#7c6f64", bg = "#3d1f1e" })
	hl("GitSignsAddInline", { bg = "#4b5e22", bold = true })
	hl("GitSignsChangeInline", { link = "GitSignsAddInline" })
	hl("GitSignsDeleteInline", { bg = "#6b2a27", bold = true })
	hl("GitSignsAddLnInline", { link = "GitSignsAddInline" })
	hl("GitSignsChangeLnInline", { link = "GitSignsAddInline" })
	hl("GitSignsDeleteLnInline", { link = "GitSignsDeleteInline" })
	hl("GitSignsDeleteVirtLnInLine", { link = "GitSignsDeleteInline" })
end
review_highlights()
vim.api.nvim_create_autocmd("ColorScheme", { callback = review_highlights })

-- Gitsigns
-- Symbols instead of coloured bars, so added / changed / deleted read apart
-- without relying on colour. Hidden until review mode (<leader>gh) shows them.
require("gitsigns").setup({
	signcolumn = false,
	-- Files an agent creates are untracked. Without this gitsigns skips them, so
	-- review mode and the accept/reject keys don't exist in their buffers.
	attach_to_untracked = true,
	signs = {
		add = { text = "+" },
		change = { text = "~" },
		delete = { text = "_" },
		topdelete = { text = "‾" },
		changedelete = { text = "~" },
	},
	-- Staged lines stay visible, but with their own mark. Hiding them made an
	-- accepted file look identical to an untouched one, which matters when an
	-- agent edits files you never opened: empty would mean both "nothing
	-- happened" and "reviewed and accepted". The default dim is too subtle to
	-- tell apart, so reviewed hunks get a check of their own instead.
	signs_staged_enable = true,
	signs_staged = {
		add = { text = "✓" },
		change = { text = "✓" },
		delete = { text = "✓" },
		topdelete = { text = "✓" },
		changedelete = { text = "✓" },
	},
	on_attach = function(bufnr)
		local gs = require("gitsigns")
		local function map(mode, lhs, rhs, desc)
			vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
		end

		-- nav + inline preview: deletions and changes render as virtual lines
		-- right where they happened. Pure additions show nothing extra, which
		-- is correct, the added lines are already on screen. No float pops.
		local function nav(dir)
			return function()
				goto_hunk(dir)
			end
		end
		map("n", "]c", nav("next"), "Next hunk")
		map("n", "[c", nav("prev"), "Previous hunk")
		-- ]c skips staged hunks; these jump to the already accepted ones.
		map("n", "]C", function()
			gs.nav_hunk("next", { target = "staged" })
		end, "Next staged hunk")
		map("n", "[C", function()
			gs.nav_hunk("prev", { target = "staged" })
		end, "Previous staged hunk")

		-- Staging clears the marks, so in review mode what stays lit is unreviewed.
		map("n", "<leader>gh", function()
			set_review_mode(not review_mode)
		end, "Review mode: show/hide changes PR-style")

		-- y/n: accept (stage) or reject (discard). stage_hunk toggles, so on an
		-- already accepted hunk it would silently unstage it, and staged lines have
		-- no signs to warn you. gy therefore only ever accepts, and undoing an accept
		-- is its own key: <leader>gu for the ✓ hunk under the cursor, <leader>gU for the file.
		local function unstaged_hunk_at_cursor()
			local line = vim.fn.line(".")
			for _, h in ipairs(gs.get_hunks(bufnr) or {}) do
				local first = math.max(h.added.start, 1)
				if line >= first and line <= first + math.max(h.added.count, 1) - 1 then
					return true
				end
			end
			return false
		end
		-- Staging is a git apply plus a settle delay inside gitsigns, so gy jumps to
		-- the next hunk first and stages in the background. It stages by line range,
		-- not by cursor, so the jump can't redirect it, and a hunk still being staged
		-- is skipped by the next gy. Staging leaves line numbers alone, so the target
		-- picked up front stays right. A pure deletion has no lines of its own to
		-- range over, so it stages at the cursor and jumps once that is done.
		local staging, seen = {}, {}
		local function first_line(h)
			return math.max(h.added.start, 1)
		end
		local function open_hunks()
			local hunks = gs.get_hunks(bufnr) or {}
			-- gitsigns empties its list while it re-diffs after a stage.
			if #hunks == 0 and next(staging) then
				hunks = seen
			end
			seen = hunks
			return vim.tbl_filter(function(h)
				return not staging[first_line(h)]
			end, hunks)
		end
		map("n", "gy", function()
			local open, line, i = open_hunks(), vim.fn.line("."), nil
			for k, h in ipairs(open) do
				if line >= first_line(h) and line <= first_line(h) + math.max(h.added.count, 1) - 1 then
					i = k
					break
				end
			end
			if not i then
				return vim.notify("Nothing to accept here")
			end
			local hunk = table.remove(open, i)
			local top, deletion = first_line(hunk), hunk.added.count == 0
			local target = open[i] or open[1]
			local function jump()
				if not target or vim.api.nvim_get_current_buf() ~= bufnr then
					return
				end
				vim.cmd("normal! m'")
				vim.api.nvim_win_set_cursor(0, { first_line(target), 0 })
				vim.cmd("normal! ^")
				if not review_mode then
					vim.schedule(gs.preview_hunk_inline)
				end
			end
			vim.b[bufnr].review_accepting = true
			staging[top] = true
			gs.stage_hunk(not deletion and { top, top + hunk.added.count - 1 } or nil, nil, function(err)
				staging[top] = nil
				if err then
					return vim.notify("Accept failed: " .. err, vim.log.levels.ERROR)
				end
				if deletion then
					vim.schedule(jump)
				end
			end)
			if not deletion then
				jump()
			end
		end, "Accept hunk (stage) and go to the next one in this file")
		local function in_head()
			local path = vim.api.nvim_buf_get_name(bufnr)
			local cmd = { "git", "-C", vim.fs.dirname(path), "cat-file", "-e", "HEAD:./" .. vim.fs.basename(path) }
			return vim.system(cmd):wait().code == 0
		end
		-- Off an unstaged hunk, stage_hunk unstages the staged hunk under the cursor.
		-- A new file's staged hunk is its whole index copy, and unstaging that would
		-- leave an empty file staged, so take the file out of the index instead.
		map("n", "<leader>gu", function()
			if unstaged_hunk_at_cursor() then
				return vim.notify("Not accepted yet; gy accepts it")
			end
			if in_head() then
				gs.stage_hunk()
			else
				gs.reset_buffer_index()
			end
		end, "Undo accept of this hunk (unstage)")
		map("n", "<leader>gU", gs.reset_buffer_index, "Undo all accepts in this file (unstage)")
		map("v", "gy", function()
			gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
		end, "Accept selected lines")
		map("n", "gY", function()
			vim.b[bufnr].review_accepting = true
			gs.stage_buffer()
		end, "Accept whole file")

		map("n", "<leader>gn", gs.reset_hunk, "Reject hunk (discard)")
		map("v", "<leader>gn", function()
			gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
		end, "Reject selected lines")
		map("n", "<leader>gN", gs.reset_buffer, "Reject all changes in file")

		map({ "o", "x" }, "ih", gs.select_hunk, "Hunk text object")
	end,
})

-- Review loop: jump between files Copilot touched
vim.keymap.set("n", "<leader>gg", builtin.git_status, { desc = "Changed files" })

local function open_review()
	local items = unreviewed()
	if not items then
		return vim.notify("not a git repo", vim.log.levels.ERROR)
	end
	if #items == 0 then
		return vim.notify("Nothing left to review")
	end
	vim.fn.setqflist({}, " ", { items = items, title = "Unreviewed (" .. #items .. ")" })
	set_review_mode(true)
	vim.cmd("copen")
end
vim.keymap.set("n", "<leader>gr", open_review, { desc = "Review: files with unreviewed changes" })

-- Agents commit on their own branch. <leader>gR turns the branch's commits since
-- the default branch back into unstaged changes, so the normal loop reviews them.
vim.keymap.set("n", "<leader>gR", function()
	local function git(args)
		local res = vim.system(vim.list_extend({ "git" }, args), { text = true }):wait()
		return res.code == 0 and vim.trim(res.stdout or "") or nil
	end
	local head = git({ "rev-parse", "--abbrev-ref", "HEAD" })
	if not head then
		return vim.notify("not a git repo", vim.log.levels.ERROR)
	end
	local name = (git({ "rev-parse", "--abbrev-ref", "origin/HEAD" }) or "origin/main"):gsub("^origin/", "")
	if head == name then
		return vim.notify("On " .. name .. ": nothing to uncommit", vim.log.levels.WARN)
	end
	-- Worktrees branch from origin/<default>; a stale local <default> would uncommit upstream work too.
	local default = name
	if git({ "rev-parse", "--verify", "--quiet", "refs/remotes/origin/" .. name }) then
		default = "origin/" .. name
	end
	local base = git({ "merge-base", "HEAD", default })
	local count = base and tonumber(git({ "rev-list", "--count", base .. "..HEAD" }))
	if not count or count == 0 then
		return vim.notify("No commits since " .. default)
	end
	local msg = ("Uncommit %d commit(s) on %s since %s for review?"):format(count, head, default)
	if vim.fn.confirm(msg, "&Yes\n&No", 2) ~= 1 then
		return
	end
	if not git({ "reset", "--mixed", "--quiet", base }) then
		return vim.notify("git reset failed", vim.log.levels.ERROR)
	end
	vim.cmd("checktime")
	open_review()
end, { desc = "Review branch: uncommit it since the default branch" })

-- Opening a file from the review list (]q, Enter in quickfix) lands on its first
-- unreviewed hunk. gitsigns diffs asynchronously, so a file it hasn't diffed yet
-- jumps on its first GitSignsUpdate instead.
local function first_hunk(buf)
	local gs = require("gitsigns")
	if vim.api.nvim_get_current_buf() ~= buf or #(gs.get_hunks(buf) or {}) == 0 then
		return
	end
	vim.b[buf].review_pending = nil
	goto_hunk("first")
end

local review = vim.api.nvim_create_augroup("review_first_hunk", { clear = true })
-- Set when a drop moved the current entry onto a file you haven't opened from
-- there yet, so ]q opens that entry instead of skipping past it. Keyed to the
-- list and entry, so jumping elsewhere or moving through the list voids it.
local unvisited
vim.api.nvim_create_autocmd("BufWinEnter", {
	group = review,
	callback = function(ev)
		vim.schedule(function()
			local qf = vim.fn.getqflist({ title = 0, idx = 0, items = 0 })
			local item = qf.items[qf.idx]
			if vim.startswith(qf.title, "Unreviewed") and item and item.bufnr == ev.buf then
				unvisited = nil
				vim.b[ev.buf].review_pending = true
				first_hunk(ev.buf)
			end
		end)
	end,
})
-- A file with nothing left to review leaves the list, so the list is the
-- progress bar. The current entry moves to the file that followed it, or to the
-- one before it when the last file left. Returns how many files are left, or nil
-- when the file wasn't in the review list.
local function drop_reviewed(buf)
	local qf = vim.fn.getqflist({ id = 0, title = 0, idx = 0, items = 0 })
	if not vim.startswith(qf.title, "Unreviewed") then
		return
	end
	for i, item in ipairs(qf.items) do
		if item.bufnr == buf then
			vim.b[buf].review_dropped = item.text
			table.remove(qf.items, i)
			local idx = math.min(qf.idx > i and qf.idx - 1 or qf.idx, math.max(#qf.items, 1))
			vim.fn.setqflist({}, "r", { id = qf.id, items = qf.items, idx = idx, title = "Unreviewed (" .. #qf.items .. ")" })
			if #qf.items > 0 and i == qf.idx then
				unvisited = { id = qf.id, idx = idx }
			elseif unvisited and unvisited.id == qf.id and unvisited.idx == qf.idx then
				unvisited.idx = idx
			end
			return #qf.items
		end
	end
end

local function file_done(buf, left)
	local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
	if left == 0 then
		vim.notify(("✓ %s done. Nothing left to review"):format(name))
	elseif left then
		vim.notify(("✓ %s done. %d file%s left"):format(name, left, left == 1 and "" or "s"))
	else
		vim.notify(("✓ %s done"):format(name))
	end
end

-- Undoing an accept (<leader>gu/gU) makes a dropped file unreviewed again, so it
-- comes back. The file on screen becomes the current entry again, so ]q carries on.
local function restore_reviewed(buf)
	local text = vim.b[buf].review_dropped
	vim.b[buf].review_dropped = nil
	local qf = vim.fn.getqflist({ id = 0, title = 0, idx = 0, items = 0 })
	if not vim.startswith(qf.title, "Unreviewed") then
		return
	end
	for _, item in ipairs(qf.items) do
		if item.bufnr == buf then
			return
		end
	end
	local entry = { bufnr = buf, lnum = 1, col = 1, text = text }
	local idx = math.max(qf.idx, 1)
	if buf == vim.api.nvim_get_current_buf() then
		table.insert(qf.items, math.min(idx, #qf.items + 1), entry)
		unvisited = nil
	else
		table.insert(qf.items, entry)
	end
	vim.fn.setqflist({}, "r", { id = qf.id, items = qf.items, idx = idx, title = "Unreviewed (" .. #qf.items .. ")" })
end

vim.api.nvim_create_autocmd("User", {
	group = review,
	pattern = "GitSignsUpdate",
	callback = function(ev)
		local buf = ev.data and ev.data.buffer
		if not buf then
			return
		end
		if vim.b[buf].review_pending then
			first_hunk(buf)
		end
		-- Gitsigns reports 0 hunks once before its first diff, so only a file that
		-- had hunks and now has none counts as reviewed.
		local count = #(require("gitsigns").get_hunks(buf) or {})
		-- For the statusline: only counts from a finished diff, so it doesn't flash 0 mid re-diff.
		if count > 0 or vim.b[buf].review_had_hunks then
			vim.b[buf].review_hunks = count
		end
		if count > 0 then
			vim.b[buf].review_had_hunks = true
			if vim.b[buf].review_dropped then
				restore_reviewed(buf)
			end
		elseif vim.b[buf].review_had_hunks then
			vim.b[buf].review_had_hunks = nil
			local left = drop_reviewed(buf)
			-- Only after accepting, or in review mode: undoing an edit back to clean
			-- while coding isn't a review.
			if left == 0 or review_mode or vim.b[buf].review_accepting then
				file_done(buf, left)
			end
			-- Accepting the last hunk carries on to the next file, so gy is the whole loop.
			if left and left > 0 and vim.b[buf].review_accepting and buf == vim.api.nvim_get_current_buf() then
				vim.schedule(function()
					review_next(1)
				end)
			end
		end
		if count == 0 then
			vim.b[buf].review_accepting = nil
		end
	end,
})

-- After a drop, ]q opens the new current entry (see unvisited) and counts on
-- from there. Anywhere else, including the quickfix window, it is a plain :cnext.
-- ]c in a finished file does the same.
review_next = function(n)
	n = type(n) == "number" and n or vim.v.count1
	local qf = vim.fn.getqflist({ id = 0, idx = 0, size = 0 })
	local cmd = n .. "cnext"
	if unvisited and unvisited.id == qf.id and unvisited.idx == qf.idx then
		cmd = math.min(qf.idx + n - 1, qf.size) .. "cc"
	end
	unvisited = nil
	local ok, err = pcall(vim.cmd, cmd)
	if not ok then
		vim.notify(err:gsub("^.-:E", "E"), vim.log.levels.WARN)
	end
end
vim.keymap.set("n", "]q", review_next, { desc = "Next quickfix entry" })
-- A fully accepted file never gets a hunk; don't jump later when you edit it.
vim.api.nvim_create_autocmd("BufLeave", {
	group = review,
	callback = function(ev)
		vim.b[ev.buf].review_pending = nil
		vim.b[ev.buf].review_accepting = nil
	end,
})

-- Random access into the review list: type the filename instead of scrolling.
vim.keymap.set("n", "<leader>gl", builtin.quickfix, { desc = "Review: jump to a file in the list" })
