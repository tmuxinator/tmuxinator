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
    local name quoted quote="" typed="$word" bare="${word//\\?/}" char i
    local special=$' \t!"$&\'()*;<>?[\\]`{|}'
    case $word in
        \'*) quote=\' typed=${word:1} bare=$typed ;;
        \"*) quote=\" typed=${word:1} bare="${typed//\\?/}" ;;
    esac
    # readline replaces only a part of a word that mixes quotes
    case $quote:$bare in
        :*[\"\']* | \':*\'* | \":*\"*) return 0 ;;
    esac

    while IFS= read -r name; do
        case $quote in
            "")
                quoted=""
                for (( i = 0; i < ${#name}; i++ )); do
                    char=${name:i:1}
                    if [[ $special == *"$char"* || $i$char == 0[~#] ]]; then
                        quoted+=\\
                    fi
                    quoted+=$char
                done
                ;;
            \') quoted=${name//\'/\'\\\'\'} ;;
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
        if [[ $name && ( $name == "$typed"* || $quoted == "$typed"* ) ]]; then
            COMPREPLY+=( "$quoted" )
        fi
    done <<< "$1"
}

complete -F _tmuxinator tmuxinator
