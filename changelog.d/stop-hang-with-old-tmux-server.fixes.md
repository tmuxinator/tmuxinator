- Stop tmuxinator from hanging, for example in `start`, `stop` and
  `list --active`, when the running tmux server is older than 3.2 and the
  client is 3.2 to 3.5a. With a server of 3.0a or older, which such a client
  cannot read from, say that the server needs a restart
