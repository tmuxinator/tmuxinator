- Print fatal errors to standard error so redirecting `tmuxinator debug` does
  not save an error message as a shell script. tmux `run-shell` bindings need
  `2>&1` to keep showing these messages.
