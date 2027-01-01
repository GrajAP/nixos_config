-- For small edits and showing files in class, usable without knowing Vim keys:
-- the usual Ctrl shortcuts work, the bottom line lists them and Space opens a
-- menu. Plugins come from nixpkgs (default.nix), nothing is downloaded.

vim.g.mapleader = " "
vim.g.tex_flavor = "latex"

local opt = vim.opt
opt.number = true
opt.signcolumn = "yes"
opt.scrolloff = 8
opt.wrap = false
opt.linebreak = true
opt.termguicolors = true
opt.showmode = false
opt.laststatus = 3
opt.fillchars = { eob = " " }
opt.updatetime = 250
opt.confirm = true
opt.mouse = "a"
opt.clipboard = "unnamedplus"
-- Shift and arrows select.
opt.keymodel = "startsel,stopsel"
opt.whichwrap:append("<,>,[,]")

opt.expandtab = true
opt.tabstop = 4
opt.softtabstop = 4
opt.shiftwidth = 4
opt.smartindent = true

opt.ignorecase = true
opt.smartcase = true

opt.swapfile = false
opt.undofile = true
opt.undodir = vim.env.HOME .. "/.vim/undodir"

opt.autocomplete = true
opt.complete = "o,.,w,b"
opt.completeopt = "menuone,noselect,popup,fuzzy"

-- Colors. palette.json is written by home-manager on hosts whose theme is not
-- Catppuccin.
local palette = {}
local palette_file = vim.fn.stdpath("config") .. "/palette.json"
if vim.fn.filereadable(palette_file) == 1 then
    palette.mocha = vim.json.decode(table.concat(vim.fn.readfile(palette_file), "\n"))
end
require("catppuccin").setup({
    flavour = "mocha",
    transparent_background = true,
    term_colors = true,
    color_overrides = palette,
    custom_highlights = function(c)
        return {
            LineNr = { fg = c.overlay0 },
            CursorLineNr = { fg = c.peach },
            StatusLine = { fg = c.overlay2, bg = "NONE" },
            HintKey = { fg = c.peach },
            HintFile = { fg = c.text, bold = true },
        }
    end,
})
vim.cmd.colorscheme("catppuccin-mocha")

require("mini.icons").setup()
MiniIcons.mock_nvim_web_devicons()
require("mini.files").setup({ windows = { preview = true, width_preview = 50 } })
require("mini.pairs").setup()
require("gitsigns").setup()
require("render-markdown").setup({ completions = { lsp = { enabled = false } } })
require("cloak").setup({
    highlight_group = "Comment",
    patterns = { { file_pattern = { ".env*", "wrangler.toml", ".dev.vars" }, cloak_pattern = "=.+" } },
})
require("which-key").setup({ preset = "helix", delay = 0, triggers = { { "<leader>", mode = { "n", "x" } } } })

-- Bottom line: the file on the left, the keys for the current mode on the right.
local hints = {
    n = { { "i", "type" }, { "^S", "save" }, { "^Q", "quit" }, { "^Z", "undo" }, { "^F", "find" }, { "Space", "menu" } },
    i = { { "Esc", "stop typing" }, { "^S", "save" }, { "^V", "paste" }, { "^Z", "undo" } },
    v = { { "^C", "copy" }, { "^X", "cut" }, { "Del", "delete" }, { "Esc", "cancel" } },
    c = { { "Enter", "confirm" }, { "Esc", "cancel" } },
}
function _G.hint_line()
    local mode = vim.fn.mode():lower()
    local keys = hints[mode] or (mode == "\22" and hints.v) or hints.n
    local shown = {}
    for _, hint in ipairs(keys) do
        table.insert(shown, "%#HintKey#" .. hint[1] .. "%* " .. hint[2])
    end
    return " %#HintFile#%t%* %m%r %<%=" .. table.concat(shown, "   ") .. "   %l/%L "
end
opt.statusline = "%!v:lua.hint_line()"

local function map(mode, keys, action, desc)
    vim.keymap.set(mode, keys, action, { desc = desc, silent = true })
end

map({ "n", "i", "x" }, "<C-s>", "<cmd>write<CR>", "Save")
map({ "n", "i", "x" }, "<C-q>", "<cmd>quitall<CR>", "Quit")
map({ "n", "x" }, "<C-z>", "<cmd>undo<CR>", "Undo")
map("i", "<C-z>", "<cmd>undo<CR>", "Undo")
map({ "n", "i" }, "<C-y>", "<cmd>redo<CR>", "Redo")
map("x", "<C-c>", "y", "Copy")
map("x", "<C-x>", "d", "Cut")
map("x", "<Del>", [["_d]], "Delete")
map("x", "<BS>", [["_d]], "Delete")
map("n", "<C-v>", "p", "Paste")
map("x", "<C-v>", "P", "Paste over")
map("i", "<C-v>", "<C-r><C-o>+", "Paste")
map("n", "<C-a>", "ggVG", "Select all")
map("i", "<C-a>", "<Esc>ggVG", "Select all")
vim.keymap.set("n", "<C-f>", "/", { desc = "Find" })
vim.keymap.set("i", "<C-f>", "<Esc>/", { desc = "Find" })
map("n", "<Esc>", "<cmd>nohlsearch<CR>", "Clear search")
-- Deleting a character or changing a word keeps the clipboard.
for _, keys in ipairs({ "x", "X", "c", "C" }) do
    map({ "n", "x" }, keys, '"_' .. keys, "Without copying")
end

local telescope = require("telescope.builtin")
require("telescope").setup({
    defaults = {
        sorting_strategy = "ascending",
        layout_config = { prompt_position = "top" },
        mappings = { i = { ["<Esc>"] = "close" } },
    },
})
map("n", "<leader>f", telescope.find_files, "Find file")
map("n", "<leader>r", telescope.oldfiles, "Recent files")
map("n", "<leader>s", telescope.live_grep, "Search in all files")
map("n", "<leader>e", function()
    local file = vim.api.nvim_buf_get_name(0)
    MiniFiles.open(vim.uv.fs_stat(file) and file or nil)
end, "Browse files")
map("n", "<leader>w", "<cmd>set wrap!<CR>", "Wrap long lines")
map("n", "<leader>k", telescope.keymaps, "All keys")
-- One column, no line numbers, wrapped text.
map("n", "<leader>p", function()
    require("zen-mode").toggle({
        window = {
            width = 0.7,
            backdrop = 1,
            options = { number = false, signcolumn = "no", wrap = true },
        },
        plugins = { options = { laststatus = 0 } },
    })
end, "Presentation mode")
require("which-key").add({ { "<leader>c", group = "Code" } })
map("n", "<leader>cf", vim.lsp.buf.format, "Format file")
map("n", "<leader>cd", vim.lsp.buf.definition, "Go to definition")
map("n", "<leader>cr", vim.lsp.buf.rename, "Rename everywhere")
map("n", "<leader>ch", vim.lsp.buf.hover, "Explain")
map("n", "<leader>ce", vim.diagnostic.open_float, "Show problem")

-- Language servers, only those already installed.
for server, command in pairs({
    nixd = "nixd",
    clangd = "clangd",
    basedpyright = "basedpyright-langserver",
    rust_analyzer = "rust-analyzer",
    texlab = "texlab",
}) do
    if vim.fn.executable(command) == 1 then
        vim.lsp.enable(server)
    end
end
vim.lsp.config("nixd", { settings = { nixd = { formatting = { command = { "alejandra" } } } } })
vim.diagnostic.config({ virtual_text = true, float = { border = "rounded", source = true } })

local group = vim.api.nvim_create_augroup("grajap", {})
local function on(event, callback, pattern)
    vim.api.nvim_create_autocmd(event, { group = group, pattern = pattern, callback = callback })
end

on("FileType", function(event)
    pcall(vim.treesitter.start, event.buf)
end)
on("FileType", function()
    vim.opt_local.wrap = true
end, { "markdown", "text", "tex" })
on("TextYankPost", function()
    vim.hl.on_yank({ timeout = 80 })
end)
on("BufWritePre", function()
    -- Two spaces at the end of a line are a line break in Markdown.
    if vim.bo.filetype == "markdown" or vim.bo.filetype == "diff" then
        return
    end
    local view = vim.fn.winsaveview()
    vim.cmd([[keeppatterns %s/\s\+$//e]])
    vim.fn.winrestview(view)
end)
