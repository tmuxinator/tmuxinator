- Process each project name once when deleting projects, so `delete foo foo` no
  longer offers a second configuration named `foo`, and continue deleting
  existing projects if writing a missing-project message to standard error fails
