function ginit -d "cria repo no GitHub e sobe a pasta atual"
    argparse public -- $argv
    or return 1

    set -l nome (basename $PWD)
    set -l visib --private

    if test (count $argv) -ge 1
        set nome $argv[1]
    end
    if set -q _flag_public
        set visib --public
    end

    git init
    and git add -A
    and git commit -m "first commit"
    and git branch -M main
    and gh repo create $nome $visib --source=. --remote=origin --push
end

## ginit              # repo privado, com o nome da pasta atual
## ginit meu-projeto  # repo privado com outro nome
## ginit --public     # repo público
## ginit --public meu-projeto
