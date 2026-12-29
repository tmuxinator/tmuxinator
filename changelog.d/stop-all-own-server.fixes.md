- Make `stop-all` compare the tmux server too, if it can, when it puts the
  session you are in last, and name the projects that `stop-all` and
  `list --active` skip because their file contains `<%`
  ([#1120](https://github.com/tmuxinator/tmuxinator/issues/1120))
