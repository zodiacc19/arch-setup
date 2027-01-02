if status is-interactive

    ## Variáveis ##
    set -g fish_greeting
    set -g fish_prompt_pwd_dir_length 0

    ## Inicializações ##

    # Starship
    starship init fish | source

    # Zoxide
    zoxide init fish --cmd cd | source

    # Mise
    mise activate fish | source
    
    # FZF
    fzf --fish | source

    ## Aliases ##

    # Moonbit
    alias mo="sudo moonbit"

    # Clear
    alias cls="clear"

    # Eza
    alias ls="eza --icons"
    alias ll="eza --icons -lh"
    alias la="eza --icons -a"
    alias lla="eza --icons -lah"
    alias lt="eza --icons --tree"

    # Ripgrep
    alias rg="rg -i"

    # Online Stardew Valley
    alias on-stardew ="execstack -c libGalaxy64.so && execstack -c libGalaxyCSharpGlue.so"

    # Resetar AvanteNvim
    alias reset-avante="rm -rf ~/.local/state/nvim/avante/projects"

    # Resetar Nvim
    alias reset-nvim="rm -rf ~/.local/state/nvim"

    # Instalar NVChad
    alias install-nvchad="rm -rf ~/.config/nvim && rm -rf ~/.local/state/nvim  && rm -rf ~/.local/share/nvim && git clone https://github.com/NvChad/starter ~/.config/nvim"

    # Instalar LazyVim
    alias install-lazyvim="rm -rf ~/.config/nvim ~/.local/state/nvim ~/.local/share/nvim /tmp/arch-setup \
&& git clone --depth 1 --filter=blob:none --sparse https://github.com/zodiacc19/arch-setup.git /tmp/arch-setup \
&& git -C /tmp/arch-setup sparse-checkout set outher/config/nvim \
&& cp -r /tmp/arch-setup/outher/config/nvim ~/.config/nvim \
&& rm -rf /tmp/arch-setup"

    # Instalar AstroNvim
    alias install-astronvim="rm -rf ~/.config/nvim && rm -rf ~/.local/state/nvim  && rm -rf ~/.local/share/nvim && git clone https://github.com/AstroNvim/template ~/.config/nvim"

    # Instalar LunarVim
    alias install-lunarvim="rm -rf ~/.config/nvim && rm -rf ~/.local/state/nvim  && rm -rf ~/.local/share/nvim && git clone https://github.com/lunarvim/lunarvim ~/.config/nvim"

    # Limpar histórico
    alias hc="history clear"

end
