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

# Adds the lines of $1 that continue $word to COMPREPLY. readline inserts them
# as they are, so they are quoted here, to suit a quote the word starts with.
# compgen would expand them. printf %q is not used: it may rewrite a whole name
# as $'...', which readline cannot extend as more of it is typed.
_tmuxinator_reply() {
    local name quoted quote="" typed="$word" bare="${word//\\?/}" prefix="" char i
    # a bracket expression of what the shell reads anywhere in an unquoted word
    local special=$'[][ \t!"$&\'()*;<>?\\`{|}]'
    case $word in
        \'*) quote=\' typed=${word:1} bare=$typed ;;
        \"*) quote=\" typed=${word:1} bare="${typed//\\?/}" ;;
    esac
    # readline replaces only a part of a word that mixes quotes
    case $quote:$bare in
        :*[\"\']* | \':*\'* | \":*\"*) return 0 ;;
    esac

    # what the shell reads in the typed text, found without evaluating it
    case $quote in
        # read fails for a word that ends in a lone backslash
        "") IFS= read prefix <<< "$typed" || return 0 ;;
        \') prefix=$typed ;;
        \")
            while [[ $typed ]]; do
                if [[ $typed == \\[\$\`\"\\]* ]]; then typed=${typed:1}; fi
                prefix+=${typed:0:1} typed=${typed:1}
            done
            ;;
    esac

    while IFS= read -r name; do
        if [[ ! $name || $name != "$prefix"* ]]; then continue; fi
        case $quote in
            "")
                quoted=$name
                # one match for the whole name spares most names the loop
                if [[ $name =~ $special ]]; then
                    quoted=""
                    for (( i = 0; i < ${#name}; i++ )); do
                        char=${name:i:1}
                        if [[ $char =~ $special ]]; then quoted+=\\; fi
                        quoted+=$char
                    done
                fi
                if [[ $name == [~#]* ]]; then quoted=\\$quoted; fi
                ;;
            \')
                # readline would take a leading quote for the open one
                if [[ $name == \'* ]]; then continue; fi
                quoted=${name//\'/\'\\\'\'}
                ;;
            \")
                # history expansion applies to "!" within double quotes
                if [[ $name == *!* ]]; then continue; fi
                quoted=${name//\\/\\\\}
                quoted=${quoted//\"/\\\"}
                quoted=${quoted//\$/\\\$}
                quoted=${quoted//\`/\\\`}
                ;;
        esac
        # readline leaves out the closing quote when the name ends with one
        if [[ $quote && $name == *"$quote" ]]; then
            quoted+=$quote
        fi
        COMPREPLY+=( "$quoted" )
    done <<< "$1"
}

complete -F _tmuxinator tmuxinator
