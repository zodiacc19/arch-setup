vim.env.OPENROUTER_API_KEY = ""

return {
    "yetone/avante.nvim",
    build = false,
    event = "VeryLazy",
    version = false,
    dependencies = {
        "nvim-lua/plenary.nvim",
        "MunifTanjim/nui.nvim",
        { "ColinKennedy/mega.cmdparse", dependencies = { "ColinKennedy/mega.logging" } },
    },
    opts = {
        provider = "openrouter",
        providers = {
            openrouter = {
                __inherited_from = "openai",
                endpoint = "https://openrouter.ai/api/v1",
                api_key_name = "OPENROUTER_API_KEY",
                model = "openrouter/free",
            },
        },
        selection = {
            hint_display = "none",
        },
        behaviour = {
            auto_set_keymaps = false,
        },
    },
    config = function(_, opts)
    require("avante").setup(opts)

    -- Ao carregar uma conversa, volta para o provider e o modelo deste arquivo
    local Sidebar = require("avante.sidebar")
    local reload = Sidebar.reload_chat_history
    Sidebar.reload_chat_history = function(self, ...)
    reload(self, ...)
    require("avante.config").override({
        provider = "openrouter",
        providers = { openrouter = { model = opts.providers.openrouter.model } },
    })
    require("avante.providers").openrouter = nil -- recria com o modelo atual
    end
    end,
    cmd = {
        "AvanteAsk",
        "AvanteBuild",
        "AvanteChat",
        "AvanteChatNew",
        "AvanteClear",
        "AvanteEdit",
        "AvanteFocus",
        "AvanteHistory",
        "AvanteModels",
        "AvanteRefresh",
        "AvanteShowRepoMap",
        "AvanteStop",
        "AvanteSwitchProvider",
        "AvanteToggle",
    },
    keys = {
        { "<leader>aa", "<cmd>AvanteAsk<CR>", mode = { "n", "v" }, desc = "Ask Avante" },
        { "<leader>ac", "<cmd>AvanteChat<CR>", desc = "Chat with Avante" },
        { "<leader>ae", "<cmd>AvanteEdit<CR>", mode = { "n", "v" }, desc = "Edit Avante" },
        { "<leader>af", "<cmd>AvanteFocus<CR>", desc = "Focus Avante" },
        { "<leader>ah", "<cmd>AvanteHistory<CR>", desc = "Avante History" },
        { "<leader>am", "<cmd>AvanteModels<CR>", desc = "Select Avante Model" },
        { "<leader>an", "<cmd>AvanteChatNew<CR>", desc = "New Avante Chat" },
        { "<leader>ap", "<cmd>AvanteSwitchProvider<CR>", desc = "Switch Avante Provider" },
        { "<leader>ar", "<cmd>AvanteRefresh<CR>", desc = "Refresh Avante" },
        { "<leader>as", "<cmd>AvanteStop<CR>", desc = "Stop Avante" },
        { "<leader>at", "<cmd>AvanteToggle<CR>", desc = "Toggle Avante" },
    },
}
