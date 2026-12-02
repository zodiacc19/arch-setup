return {
    {
        "akinsho/toggleterm.nvim",
        version = "*",
        opts = {
            size = 14,
            open_mapping = [[<C-t>]],
            direction = "horizontal",
            start_in_insert = true,
            insert_mappings = true,
            terminal_mappings = true,
            persist_size = true,
            close_on_exit = true,
            shell = vim.o.shell,
        },
    },
}
