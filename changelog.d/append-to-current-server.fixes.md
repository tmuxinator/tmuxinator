- Refuse `--append` when the current session is not on the tmux server that the
  project uses, instead of adding the windows to, and replacing windows of, a
  session with the same name there
- Add windows to the current session with `--append` on tmux 3.8 when its name
  contains "." or ":", and in a locale such as "C" when its name is not ASCII
