- Show window names and pane titles as written, on the versions of tmux that
  read them as formats, unless every "#" in them belongs to a short alias such
  as `#H`, a variable or user option such as `#{pane_index}` or `#{@name}`,
  "##" or a style. A name or title built from a folder name could otherwise make
  tmux run a command. Conditions, modifiers such as `#{=10:pane_title}`,
  `#(command)` and `#,` are no longer expanded in them
