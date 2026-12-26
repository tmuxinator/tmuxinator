_tmuxinator() {
    COMPREPLY=()
    local word
    word="${COMP_WORDS[COMP_CWORD]}"

    # compgen expands its word list, so it gets the quoted name of a variable,
    # and read keeps the shell from matching the results against files. read
    # fails at the end of its input, and compgen with no match, which must not
    # end a shell that has "set -e"
    if [ "$COMP_CWORD" -eq 1 ]; then
        local commands="$(tmuxinator commands)"
        local projects="$(tmuxinator completions start)"

        IFS=$' \t\n' read -r -d '' -a COMPREPLY <<< "$(
            compgen -W '$commands' -- "$word" || :
            compgen -W '$projects' -- "$word" || :
        )" || :
    elif [ "$COMP_CWORD" -eq 2 ]; then
        local words
        words=("${COMP_WORDS[@]}")
        unset words[0]
        unset words[$COMP_CWORD]
        local completions
        completions=$(tmuxinator completions "${words[@]}")
        IFS=$' \t\n' read -r -d '' -a COMPREPLY <<< "$(
            compgen -W '$completions' -- "$word" || :
        )" || :
    fi
}

complete -F _tmuxinator tmuxinator
