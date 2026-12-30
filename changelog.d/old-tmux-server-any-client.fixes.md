- Say that the tmux server needs a restart whichever version the client is, when
  the server is too old for it to read. With a client older than 3.2 or newer
  than 3.5a, `new PROJECT SESSION` wrote a project without windows, `stop` and
  `list --active` found no session, and `start` ran `on_project_first_start`
  again
