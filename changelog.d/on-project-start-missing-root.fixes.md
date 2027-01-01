- Run `on_project_start` from the nearest existing folder above a missing
  project root instead of the folder tmuxinator was invoked from, so a hook
  that creates or clones the root can use a relative path
