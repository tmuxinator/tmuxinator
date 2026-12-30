# frozen_string_literal: true

module Tmuxinator
  module TmuxVersion
    MINIMUM_TMUX_VERSION = 1.8
    UNSUPPORTED_VERSION_MSG =
      "WARNING: tmuxinator recommends tmux #{MINIMUM_TMUX_VERSION} or later."

    def self.supported?(version = Tmuxinator::Config.version)
      !version.nil? && version >= MINIMUM_TMUX_VERSION
    end
  end
end
