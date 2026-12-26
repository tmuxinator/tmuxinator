_tmuxinator() {
    COMPREPLY=()
    local word
    word="${COMP_WORDS[COMP_CWORD]}"

    if [ "$COMP_CWORD" -eq 1 ]; then
        local commands="$(tmuxinator commands)"
        local projects="$(tmuxinator completions start)"

        _tmuxinator_reply "$commands"
        _tmuxinator_reply "$projects"
    elif [ "$COMP_CWORD" -eq 2 ]; then
        local words
        words=("${COMP_WORDS[@]}")
        unset words[0]
        unset words[$COMP_CWORD]
        local completions
        completions=$(tmuxinator completions "${words[@]}")
        _tmuxinator_reply "$completions"
    fi
}

# Adds the lines of $1 that continue $word to COMPREPLY. readline inserts them
# as they are, so they are quoted here, to suit a quote the word starts with.
# compgen would expand them.
_tmuxinator_reply() {
    local name quoted quote="" typed="$word"
    case $word in
        [\"\']*) quote=${word:0:1} typed=${word:1} ;;
    esac

    while IFS= read -r name; do
        case $quote in
            "") printf -v quoted '%q' "$name" ;;
            \') quoted=${name//\'/\'\\\'\'} ;;
            \")
                quoted=${name//\\/\\\\}
                quoted=${quoted//\"/\\\"}
                quoted=${quoted//\$/\\\$}
                quoted=${quoted//\`/\\\`}
                ;;
        esac
        if [[ $name && ( $name == "$typed"* || $quoted == "$typed"* ) ]]; then
            COMPREPLY+=( "$quoted" )
        fi
    done <<< "$1"
}

complete -F _tmuxinator tmuxinator
