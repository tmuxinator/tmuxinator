- Stop `start` from failing now and then with "server exited unexpectedly" or
  "lost server" when no tmux server is running. The start script no longer
  runs `tmux start-server`, and it runs `new-session` once more if that fails
  ([#1071](https://github.com/tmuxinator/tmuxinator/issues/1071))
