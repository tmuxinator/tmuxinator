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
        unset "words[0]" "words[$COMP_CWORD]"
        local completions
        completions=$(tmuxinator completions "${words[@]}")
        _tmuxinator_reply "$completions"
    fi
}

# Adds the names in $1 that continue $word to COMPREPLY. readline inserts them
# as they are: after an open quote only those that need no escape are offered,
# and elsewhere they are escaped here. compgen would expand them, and printf %q
# may rewrite a whole name as $'...', which readline cannot extend.
_tmuxinator_reply() {
    local name quoted prefix open="" char i
    # what the shell reads anywhere in an unquoted word
    local special=$' \t!"$&\'()*;<>?[\\]`{|}'
    # what does not stand for itself within one kind of quote or the other
    local unsafe=$'*[\'"\\\\$`!]*'

    case $word in
        [\'\"]*)
            open=1 prefix=${word:1}
            if [[ $prefix == $unsafe ]]; then return 0; fi
            ;;
        *)
            # readline replaces only a part of a word that mixes quotes
            if [[ ${word//\\?/} == *[\'\"]* ]]; then return 0; fi
            # without -r, read removes the backslashes as the shell would. It
            # also drops a lone one at the end, which readline leaves when the
            # names go on with different escaped characters, and then fails
            IFS= read prefix <<< "$word" || :
            ;;
    esac

    while IFS= read -r name; do
        if [[ ! $name || $name != "$prefix"* ]]; then continue; fi
        if [[ $open ]]; then
            if [[ $name == $unsafe ]]; then continue; fi
            quoted=$name
        else
            quoted=""
            for (( i = 0; i < ${#name}; i++ )); do
                char=${name:i:1}
                if [[ $special == *"$char"* || $i$char == 0[~#] ]]; then
                    quoted+=\\
                fi
                quoted+=$char
            done
        fi
        COMPREPLY+=( "$quoted" )
    done <<< "$1"
}

complete -F _tmuxinator tmuxinator
