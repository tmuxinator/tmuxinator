# frozen_string_literal: true

module Tmuxinator
  # tmux reads an argument ending in ";" as the end of a command, and drops the
  # ";", unless the ";" is preceded by a backslash. These methods add that
  # backslash so such values reach tmux unchanged. A value that already ends in
  # "\;" is left alone: tmux reads it as ";", and existing projects rely on it.
  module TmuxArgument
    def self.escape(value)
      value.sub(/(?<!\\);\z/) { "\\;" }
    end

    # For a value that has already been escaped for the shell.
    def self.escape_shellescaped(value)
      return value unless value.end_with?(";")

      escape(value.shellsplit.join).shellescape
    end
  end
end
