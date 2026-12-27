- Stop when `tmux new-session` fails, instead of replacing the windows of a
  session that appeared while the project's hooks ran, as when a project is
  started twice. A hook that creates the project's session itself, such as the
  session group workaround in issue 806, now stops the start. Remove the hook
  and create the grouped session once the project has started, with
  `tmux new-session -d -s child -t main`. A tmux `after-new-session` hook that
  fails also stops the start on tmux 3.2 and later
