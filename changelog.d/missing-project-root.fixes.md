- Stop `start` with a message when the project root does not exist, unless
  `on_project_start` creates it, instead of running the other hooks and opening
  the windows in another folder. `stop` still kills the session, but skips
  `on_project_stop` and says so
