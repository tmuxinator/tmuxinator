# frozen_string_literal: true

module Tmuxinator
  module Util
    include Thor::Actions

    # The value as written after "key: " in a project file, quoted only when
    # YAML or ERB would otherwise read it as something else
    def self.yaml_value(value)
      text = value.to_s.dup.force_encoding(Encoding::UTF_8)
      return value unless text.valid_encoding? && !yaml_plain?(text)

      # "\x3c" is "<", so that ERB finds no tag in the value. The template's
      # other values are not UTF-8 in every locale: keep the value's encoding.
      quoted = text.to_json.gsub("<") { "\\x3c" }
      quoted.force_encoding(value.to_s.encoding)
    end

    def self.yaml_plain?(text)
      return false if text.include?("<%")

      loaded = YAML.safe_load("key: #{text}")
      loaded.keys == ["key"] && loaded["key"].to_s == text
    rescue Psych::Exception, ArgumentError
      false
    end
    private_class_method :yaml_plain?

    def exit!(msg)
      puts msg
      Kernel.exit(1)
    end

    def yes_no(condition)
      condition ? say("Yes", :green) : say("No", :red)
    end

    def current_session_name
      return "" unless ENV.key?("TMUX")

      `tmux display-message -p "#S"`.strip
    end
  end
end
