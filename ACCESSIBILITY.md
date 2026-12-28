# Accessibility

We treat accessibility problems as bugs. Volunteers maintain tmuxinator, so
there is no deadline for a fix. We do not claim conformance to WCAG or any
other standard.

## What helps

- tmuxinator's messages are plain words, and color only adds emphasis. For
  example, `tmuxinator doctor` answers Yes or No.
- Setting `NO_COLOR` to a non-empty value turns off color in messages and
  questions, as do `TERM=dumb` and piping the output.

## Known limits

- As far as we know, nobody has tested tmuxinator with a screen reader.
- tmux and your terminal draw panes and windows. Please report problems with
  those to their projects.

## Reporting a problem

[Open an issue](https://github.com/tmuxinator/tmuxinator/issues/new/choose) and
name your terminal, your tmux version (`tmux -V`) and any assistive tool you
use.
