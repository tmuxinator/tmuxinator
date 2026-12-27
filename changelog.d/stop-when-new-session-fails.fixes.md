- Stop when `tmux new-session` fails, instead of replacing the windows of a
  session that appeared meanwhile, as when a project is started twice. The start
  now also stops when a hook or `tmux.conf` already created the project's
  session, or when a tmux `after-new-session` hook fails on tmux 2.6 and later.
  For the session group workaround in issue 806, remove the hook and run
  `tmux new-session -d -s child -t main` once the project has started
