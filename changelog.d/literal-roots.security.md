- Pass project and window roots to tmux 1.9 and later as plain paths. tmux read
  a "#" in them as the start of a format, so the name of a folder could make
  tmux run a command or open panes somewhere else. Update if you use roots that
  depend on the current directory. A tmux format written in a root on purpose
  is no longer expanded, and a "#" that you doubled by hand in a root has to be
  single again
