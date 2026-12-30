#compdef _tmuxinator tmuxinator

_tmuxinator() {
  local commands projects descriptions
  commands=(${(f)"$(tmuxinator commands zsh)"})
  projects=(${(f)"$(tmuxinator completions start)"})

  if (( CURRENT == 2 )); then
    # _describe reads "name:description", so escape : and \ in the names
    descriptions=(${${projects//\\/\\\\}//:/\\:})
    _alternative \
      'commands:: _describe -t commands "tmuxinator subcommands" commands' \
      'projects:: _describe -t projects "tmuxinator projects" descriptions'
  else
    case $words[2] in
      start|s|stop|st|debug)
        if [[ $words[CURRENT-1] == (-p|--project-config) ]]; then
          _files
        elif [[ $words[CURRENT] == --project-config=* ]] &&
             compset -P 1 '*='; then
          _files
        elif (( CURRENT == 3 )); then
          _arguments '*:projects:($projects)'
        fi
      ;;
      delete|rm|d)
        _arguments '*:projects:($projects)'
      ;;
      copy|cp|c|open|o|edit|e)
        if (( CURRENT == 3 )); then
          _arguments '*:projects:($projects)'
        fi
      ;;
    esac
  fi

  return
}


# Local Variables:
# mode: Shell-Script
# sh-indentation: 2
# indent-tabs-mode: nil
# sh-basic-offset: 2
# End:
# vim: ft=zsh sw=2 ts=2 et
