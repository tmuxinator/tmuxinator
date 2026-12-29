- Target a project's tmux session by its exact name on tmux 2.1 and later, so
  `stop` and `start` no longer act on another session whose name begins with
  the project's name. `stop` succeeds when `on_project_stop` has already ended
  the session. tmux 1.8 keeps the previous targets
  ([#1063](https://github.com/tmuxinator/tmuxinator/issues/1063))
