- Stop `--append` before it changes a window when the project's tmux commands do
  not reach the current session, for example because of its socket or a hook,
  instead of replacing windows of a session on another tmux server (tmux 1.8 and
  later)
- Add windows to the current session with `--append` on tmux 3.8 when its name
  contains "." or ":", and in a locale such as "C" when its name is not ASCII
