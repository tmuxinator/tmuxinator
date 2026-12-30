# frozen_string_literal: true

module Tmuxinator
  # How a project's name becomes the name of its tmux session
  module SessionName
    # A "$" that tmux 3.2 to 3.4 escape in a session name
    VARIABLE_DOLLAR = /\$(?=[A-Za-z_{])/.freeze
    # Names that tmux 3.2 to 3.8 may store with added backslashes
    ESCAPED_BY_TMUX = Regexp.union("\\", VARIABLE_DOLLAR)
    # OpenBSD's tmux gives the version of OpenBSD, and works like 3.8 up to 8.0
    OPENBSD_LIKE_3_8 = (5.0..8.0).freeze

    # "." and ":" separate the parts of a target, and tmux before 3.8 rewrites
    # or refuses them in a session name. A target starting with "$" is read as a
    # session ID.
    def self.rewrite(name)
      name.tr(".:", "__").sub(/\A\$/, "_")
    end

    # tmux reads a final "\;" in an argument as ";"
    def self.tmux_reading(value)
      value.sub(/\\;\z/) { ";" }
    end

    # The name as `tmux ls` shows a new session called +name+. 3.2 to 3.8
    # double the backslashes, 3.9 and later do not. 3.2 to 3.4
    # also put a backslash before a "$" that could start a variable. 3.4 lists
    # a second one, which a target must not have: pass listed: false for that
    # form. The block gives the tmux version and is called only when needed.
    def self.stored(name, listed: true)
      session = tmux_reading(name)
      return session unless session.match?(ESCAPED_BY_TMUX)

      version = yield
      return session if version < 3.2
      return session if version >= 3.9 && !OPENBSD_LIKE_3_8.cover?(version)

      session = session.gsub("\\") { "\\\\" }
      return session if version >= 3.5

      escape = listed && version >= 3.4 ? "\\\\" : "\\"
      session.gsub(VARIABLE_DOLLAR) { "#{escape}$" }
    end
  end
end
