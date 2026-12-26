# frozen_string_literal: true

module Tmuxinator
  module Util
    include Thor::Actions

    # Line breaks, which end a YAML comment, and other characters that YAML
    # does not accept as they are
    YAML_UNWRITABLE =
      /[\x00-\x08\x0A-\x1F\x7F-\u009F\u2028\u2029\uFFFE\uFFFF]/.freeze
    # The value as written after "key: " in a project file, quoted only when
    # YAML or ERB would otherwise read it as something else
    def self.yaml_value(value)
      text, transcoded = as_utf8(value.to_s)
      return value unless text.valid_encoding? && !yaml_plain?(text)

      # "\x3c" is "<", so that ERB finds no tag in the value
      quoted = text.to_json.gsub("<") { "\\x3c" }.
               gsub(YAML_UNWRITABLE) { |char| format("\\u%04x", char.ord) }
      in_encoding_of(value.to_s, quoted, transcoded)
    end

    # The value as written in a comment of a project file, which ERB reads too
    def self.yaml_comment(value)
      text, transcoded = as_utf8(value.to_s)
      text = text.scrub("?").gsub(YAML_UNWRITABLE, " ").gsub("<%", "< %")
      in_encoding_of(value.to_s, text, transcoded)
    end

    # The characters that the string's bytes are read as in a project file:
    # UTF-8, or else the locale's encoding (see Project.read_template). Also
    # tells whether it took transcoding to get them.
    def self.as_utf8(string)
      utf8 = string.dup.force_encoding(Encoding::UTF_8)
      return [utf8, false] if utf8.valid_encoding?

      [string.encode(Encoding::UTF_8), true]
    rescue EncodingError
      [utf8, false]
    end

    # The template's other values are not UTF-8 in every locale: go back to the
    # original encoding, so that they can be written together
    def self.in_encoding_of(original, text, transcoded)
      return text.encode(original.encoding) if transcoded

      text.force_encoding(original.encoding)
    end

    def self.yaml_plain?(text)
      return false if text.include?("<%")

      loaded = YAML.safe_load("key: #{text}")
      return false unless loaded.keys == ["key"]

      # Project#name takes false as unset, and a list or a map is not a name
      case loaded["key"]
      when String, Numeric, true then loaded["key"].to_s == text
      else false
      end
    rescue Psych::Exception, ArgumentError
      false
    end
    private_class_method :as_utf8, :in_encoding_of, :yaml_plain?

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
