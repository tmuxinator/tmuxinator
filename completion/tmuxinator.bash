_tmuxinator() {
    COMPREPLY=()
    local word previous="" current start piece before
    word="${COMP_WORDS[COMP_CWORD]}"
    start=$COMP_CWORD
    if [[ $COMP_CWORD -gt 0 ]]; then
        previous=${COMP_WORDS[COMP_CWORD-1]-}
    fi
    current=${2-$word}

    case ${COMP_WORDS[1]-} in
        start|s|stop|st|debug|delete|rm|d)
            case $previous in
                '>'|'>>'|'<'|'>|'|'&>'|'&>>'|'<>'|'<<'|'<<-'|'<<<'|'<&'|'>&')
                    _tmuxinator_complete_files
                    return 0
                    ;;
            esac
            ;;
    esac

    case ${COMP_WORDS[1]-} in
        start|s|stop|st|debug)
            if [[ $word == --project-config=* && ${2-} == --project-config=* ]]; then
                # Without '=' in COMP_WORDBREAKS, Readline replaces the whole option.
                word=${word#*=}
                local prefix
                IFS= read prefix <<< "$word" || :
                _tmuxinator_reply "$(compgen -f -- "$prefix" || :)" --project-config=
                return 0
            elif [[ $word == --project-config=* || $previous == -p ||
                    $previous == --project-config ||
                    ( ( $previous == = || $previous == '="' || $previous == "='" ) &&
                      ${COMP_WORDS[COMP_CWORD-2]-} == --project-config ) ]]; then
                _tmuxinator_complete_files
                return 0
            fi
            ;;
    esac

    if [[ ${COMP_LINE+x} ]] && _tmuxinator_before_cursor; then
        while [ "$start" -gt 2 ]; do
            piece=${COMP_WORDS[start-1]-}
            if [[ -z $piece || $before != *"$piece$word" ]]; then
                break
            fi
            word=$piece$word
            start=$((start - 1))
        done
    fi

    if [ "$COMP_CWORD" -eq 1 ]; then
        local commands="$(tmuxinator commands)"
        local projects="$(tmuxinator completions start)"

        _tmuxinator_reply "$commands"
        _tmuxinator_reply "$projects"
    elif [ "$start" -eq 2 ] ||
         [[ $start -gt 2 && ( ${COMP_WORDS[1]-} == delete ||
            ${COMP_WORDS[1]-} == rm || ${COMP_WORDS[1]-} == d ) ]]; then
        local completions
        completions=$(tmuxinator completions "${COMP_WORDS[1]}")
        _tmuxinator_reply "$completions"
    fi
}

_tmuxinator_complete_files() {
    # Let Readline preserve tilde expansion and continue through directories.
    if type compopt >/dev/null 2>&1; then
        compopt -o default 2>/dev/null || :
    fi
}

# Sets the caller's $before to the text before the cursor. COMP_POINT counts
# bytes before Bash 4.3 and characters since. Fails if LC_ALL is read-only there.
_tmuxinator_before_cursor() {
    case ${BASH_VERSINFO[0]-}.${BASH_VERSINFO[1]-} in
        3.*|4.[0-2]) local LC_ALL=C 2>/dev/null || return ;;
    esac
    before=${COMP_LINE:0:${COMP_POINT-0}}
}

# Adds the names in $1 that continue $word to COMPREPLY. readline inserts them
# as they are: after an open quote only those that need no escape are offered,
# and elsewhere they are escaped here. compgen would expand them, and printf %q
# may rewrite a whole name as $'...', which readline cannot extend.
_tmuxinator_reply() {
    local name quoted prefix retained="" open="" char i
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
            # Bash 3 keeps the whole word but Readline may replace only a
            # suffix. Decode the part Readline keeps, too.
            if [[ $word != "$current" ]]; then
                local before left=$word
                if [[ ${COMP_LINE+x} ]] && _tmuxinator_before_cursor; then
                    while [[ $before != *"$left" ]]; do
                        left=${left%?}
                    done
                fi
                if [[ $left != "$current" && $left == *"$current" ]]; then
                    IFS= read retained <<< "${left%"$current"}" || :
                fi
            fi
            ;;
    esac

    while IFS= read -r name; do
        if [[ ! $name || $name != "$prefix"* ]]; then continue; fi
        name=${name#"$retained"}
        if [[ $open ]]; then
            if [[ $name == $unsafe ]]; then continue; fi
            quoted=$name
        else
            quoted=""
            for (( i = 0; i < ${#name}; i++ )); do
                char=${name:$i:1}
                if [[ $special == *"$char"* || $i$char == 0[~#] ]]; then
                    quoted+=\\
                fi
                quoted+=$char
            done
        fi
        COMPREPLY+=( "${2-}$quoted" )
    done <<< "$1"
}

if type compopt >/dev/null 2>&1; then
    complete -F _tmuxinator tmuxinator
else
    # Bash 3 can only enable the Readline fallback for the whole command.
    complete -o default -F _tmuxinator tmuxinator
fi
