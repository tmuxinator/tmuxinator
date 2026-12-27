- In a directory with a `.tmuxinator.yml`, act on the project that you name, also
  with command aliases such as `s` and `st`. A name that does not exist is now an
  error instead of starting, stopping, copying or deleting the local project
- Pass a `key=value` setting given in place of the project name, as in
  `tmuxinator start env=dev`, to the local project instead of ignoring it
