- Create sessions whose names contain "#" under that name on tmux 2.7 and
  later, which read it as a format: "a##b" became "a#b" and "#(...)" ran as a
  command
- Set up, find and stop sessions whose names have "$" before a letter, "_"
  or "{" on tmux 3.2 to 3.4, which only got their first window
- Add windows to the current session with `--append` when its name starts
  with "$", instead of to the session with that ID
- Show projects such as "a.b", whose session tmux stores under another form of
  the name, as running in `list --active`
- Select the `startup_window` named in the project file when tmux would read
  its name as something else, such as "a.b", "=w" or "!"
- Make `new`, `edit` and `copy` work for project names with spaces or
  characters such as "(" or ";", which the shell read as part of its command
- Write names such as "[x]" or "a: b" to new project files as text
- List project names as they are written in Bash completion, which expanded
  names containing "$", backticks or "*"
