- In a directory with a `.tmuxinator.yml`, act on the project that you name, also
  with command aliases such as `s` and `st`. `start`, `stop` and `debug` use the
  local file without a name, for `.` and for its own `name`. Other names,
  including `local`, are no longer read as the local project
- Pass a `key=value` setting given in place of the project name, as in
  `tmuxinator start env=dev`, to the local project with every spelling of
  `start` and `debug`
