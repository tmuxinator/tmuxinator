- Create sessions whose names contain "#" under that name on tmux 2.7 and
  later, which read it as a format: "a##b" became "a#b" and "#(...)" ran as a
  command
- Set up, find and stop sessions whose names have "$" before a letter, "_"
  or "{" on tmux 3.2 to 3.4, which only got their first window
- Add windows to the current session with `--append` when its name starts
  with "$", instead of to the session with that ID
- Add windows to the current session with `--append` when its name starts or
  ends with a space, instead of to a session named without it
- Stop the current session last with `stop-all` when its name starts or ends
  with a space
- Show projects such as "a.b", whose session tmux stores under another form of
  the name, as running in `list --active`
