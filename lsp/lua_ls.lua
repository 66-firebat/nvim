return {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    root_markers = {
        { '.luarc.json', '.luarc.jsonc' },
        '.stylua.toml',
        'stylua.toml',
        'selene.toml',
        'selene.yml',
        '.git',
    },
    settings = {
        Lua = {
            -- Merged from the former lua/config/lsp/luals.lua.
            runtime = {
                version = 'LuaJIT',
            },
            diagnostics = {
                disable = { "missing-fields" },
                globals = {
                    "vim",
                    "Snacks",
                },
            },
            hint = {
                enable = true,
                setType = false,
                paramType = true,
                paramName = "Disable",
                semicolon = "Disable",
                arrayIndex = "Disable",
            },
        },
    },
}
