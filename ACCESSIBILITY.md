# Accessibility

We treat accessibility problems as bugs. Volunteers maintain tmuxinator, so
there is no deadline for a fix. We do not claim conformance to WCAG or any
other standard.

## What helps

- tmuxinator's messages are plain words, and color only adds emphasis. For
  example, `tmuxinator doctor` answers Yes or No.
- Setting `NO_COLOR` to a non-empty value turns off color in messages and
  questions, as do `TERM=dumb` and piping the output (one exception below).

## Known limits

- As far as we know, nobody has tested tmuxinator with a screen reader.
- Two warnings about pane titles are yellow even with `NO_COLOR`, `TERM=dumb`
  or a pipe.
- Yes/no questions use Ruby's line editor, which writes cursor control codes
  even with `NO_COLOR` or into a pipe. With `TERM=dumb`, a question can appear
  twice. With the output piped, it may not show until you have answered.
- tmux and your terminal draw panes and windows. Please report problems with
  those to their projects.

## Reporting a problem

[Open an issue](https://github.com/tmuxinator/tmuxinator/issues/new/choose) and
name your terminal, your tmux version (`tmux -V`) and any assistive tool you
use.
