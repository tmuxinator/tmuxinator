# frozen_string_literal: true

module Tmuxinator
  # tmux reads an argument ending in ";" as the end of a command, and drops the
  # ";", unless the ";" is preceded by a backslash. These methods add that
  # backslash so such values reach tmux unchanged. A value that already ends in
  # "\;" is left alone: tmux reads it as ";", and existing projects rely on it.
  module TmuxArgument
    # What a format may hold in a window name or pane title: the aliases such as
    # "#H", "#{pane_index}" or "#{@option}", "##" and the start of a style
    SIMPLE_FORMAT = /\#(?:[DFHIPSTWh\#\[]|\{(?:@[\w-]+|\w+)\})/.freeze

    # What pane_title_format may hold: the above, "#," and "#}", conditions,
    # comparisons, and "#{...}" lookups with a length, padding, basename,
    # dirname or time modifier. None of these runs a command or expands a value
    # as a format again.
    BORDER_FORMAT = /
      \#(?:
        [DFHIPSTWh\#\[,}] |
        \{(?:
          (?:(?:=-?\d+|p-?\d+|[bdt]):)?@?[\w-]+\} |
          \?(?:@?[\w-]+,|(?=\#\{)) |
          (?:==|!=|<=|>=|<|>|\|\||&&):
        )
      )
    /x.freeze

    # A shell variable by name, which socket settings may still use
    VARIABLE = /(\$(?:[A-Za-z_]\w*|\{[A-Za-z_]\w*\}))/.freeze

    # Words, in any case, that "send-keys" takes for a key to press. "C-c",
    # "M-x" and "^L" are not here: projects use them to press keys on purpose.
    # Nor are the keypad, mouse and user keys, which no command is named like.
    KEY_NAME = /\A(?:
      up|down|left|right|home|end|insert|ic|delete|dc|
      page(?:up|down)|pgup|pgdn|[np]page|
      enter|escape|space|b?tab|bspace|f(?:[1-9]|1\d|20)|any|none
    )\z/xi.freeze

    # A socket name or path as a shell word. "~" at the start and "$VAR" or
    # "${VAR}" still expand, to one word. Everything else is literal.
    def self.escape_expandable(value)
      tilde = value[%r{\A~[\w.-]*(?=/|\z)}].to_s
      parts = value[tilde.length..].split(VARIABLE)
      words = parts.each_with_index.map do |part, index|
        next "\"#{part}\"" if index.odd?

        part.empty? ? "" : part.shellescape
      end
      tilde + words.join
    end

    # Whether every "#" of a pane_title_format is part of BORDER_FORMAT
    def self.border_format?(value)
      !value.gsub(BORDER_FORMAT, "").include?("#")
    end

    def self.escape(value)
      value.sub(/(?<!\\);\z/) { "\\;" }
    end

    # The arguments, escaped for the shell, that make "send-keys" type +text+.
    # A key name is passed one letter at a time, as only a whole argument is
    # looked up as a key and "-l" would also hold for the "C-m" that follows.
    # "--" keeps text that begins with "-" from being read as options.
    def self.typed(text)
      return text.chars.join(" ") if text.match?(KEY_NAME)

      typed = escape(text).shellescape
      text.start_with?("-") ? "-- #{typed}" : typed
    end

    # For a value that tmux reads as a format, where "##" means "#". tmux 3.2
    # and later keep a run of "#" before "[" as written.
    def self.escape_format(value, tmux_version)
      literal = value.gsub(/#+\[?/) do |run|
        next run if run.end_with?("[") && tmux_version >= 3.2

        run.gsub("#", "##")
      end
      escape(literal)
    end

    # Whether every "#" of a format is part of something in SIMPLE_FORMAT
    def self.simple_format?(value)
      !value.gsub(SIMPLE_FORMAT, "").include?("#")
    end

    # For a value that has already been escaped for the shell.
    def self.escape_shellescaped(value)
      return value unless value.end_with?(";")

      escape(value.shellsplit.join).shellescape
    end
  end
end
