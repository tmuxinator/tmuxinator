- Make `stop-all` and `list --active` look for a project on the tmux server that
  its `socket_name`, `socket_path` or `tmux_command` leads to, unless the project
  file uses ERB or its `tmux_command` is another command than tmux
