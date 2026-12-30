- Stop `start` (also with `--append`) with a message when the project root does
  not exist, unless `on_project_start` creates it, instead of running the other
  hooks and opening the windows in another folder. Projects whose windows all set
  an absolute `root` still start. `stop` still kills the session, but skips
  `on_project_stop` and says so. A running session is still attached. If `pre`,
  `pre_window`, `on_project_first_start` or a window or pane command creates your
  root, move that to `on_project_start`, which runs on every start and so must be
  safe to repeat
