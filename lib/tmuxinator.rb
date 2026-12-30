# frozen_string_literal: true

require "erubi"
require "fileutils"
require "io/console"
require "json"
require "securerandom"
require "shellwords"
require "tempfile"
require "thor"
require "thor/version"
require "yaml"

module Tmuxinator
end

require "tmuxinator/tmux_version"
require "tmuxinator/util"
require "tmuxinator/tmux_argument"
require "tmuxinator/session_name"
require "tmuxinator/deprecations"
require "tmuxinator/wemux_support"
require "tmuxinator/cli"
require "tmuxinator/config"
require "tmuxinator/doctor"
require "tmuxinator/hooks"
require "tmuxinator/hooks/project"
require "tmuxinator/pane"
require "tmuxinator/project"
require "tmuxinator/window"
require "tmuxinator/version"
