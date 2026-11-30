# bash completion for docscan                                   -*- shell-script -*-

_docscan() {
    local cur prev
    cur=${COMP_WORDS[COMP_CWORD]}
    prev=${COMP_WORDS[COMP_CWORD-1]}
    case $prev in
        -d|--device)
            local IFS=$'\n'
            # shellcheck disable=SC2207
            COMPREPLY=($(compgen -W "$(docscan --list 2>/dev/null | cut -f1)" -- "$cur"))
            return ;;
        -m|--mode)       mapfile -t COMPREPLY < <(compgen -W "Color Gray Lineart" -- "$cur"); return ;;
        -r|--resolution) mapfile -t COMPREPLY < <(compgen -W "75 100 150 200 300 600 1200" -- "$cur"); return ;;
        -s|--source)     mapfile -t COMPREPLY < <(compgen -W "Flatbed ADF" -- "$cur"); return ;;
        -o|--output-dir) mapfile -t COMPREPLY < <(compgen -d -- "$cur"); return ;;
        -q|--jpeg-quality) mapfile -t COMPREPLY < <(compgen -W "0 60 75 85 95" -- "$cur"); return ;;
        --lang)          mapfile -t COMPREPLY < <(compgen -W "en pl" -- "$cur"); return ;;
        --ocr-lang)      mapfile -t COMPREPLY < <(compgen -W "$(tesseract --list-langs 2>/dev/null | tail -n +2)" -- "$cur"); return ;;
    esac
    mapfile -t COMPREPLY < <(compgen -W "-d --device -m --mode -r --resolution -s --source -o --output-dir
        -q --jpeg-quality --ocr --no-ocr --ocr-lang --lang --demo -L --list --doctor --deps-command
        -h --help -V --version" -- "$cur")
}
complete -F _docscan docscan
