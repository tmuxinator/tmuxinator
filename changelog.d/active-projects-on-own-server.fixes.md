- Make `stop-all` and `list --active` look for a project on the tmux server that
  its `socket_name`, `socket_path` or `tmux_command` leads to, unless the project
  file uses ERB or its `tmux_command` or `tmux_options` have variables or more
  than tmux and options for reaching a server. This needs tmux 2.1 or newer
