# frozen_string_literal: true

require "tempfile"

module Tmuxinator
  module Util
    include Thor::Actions

    # tmux says this when the server is too old for the client. Servers from
    # 3.1c or older also keep the write end of a pipe open after a client from
    # 3.2 to 3.5a exits, so reading the pipe never returns (tmux/tmux#2659).
    OLD_SERVER_MSG = "The running tmux server is older than the tmux client. " \
                     "Restart it with `tmux kill-server` and try again."

    # Run a command and read its output through temporary files instead of
    # pipes. When a 3.1c or older server drops output without a message,
    # comparing its version with the client's tells it apart from no output.
    def self.capture(command, client: nil)
      out_file = Tempfile.new("tmuxinator-output")
      err_file = Tempfile.new("tmuxinator-error")
      out_file.close
      err_file.close
      system("#{command} > #{out_file.path.shellescape} " \
             "2> #{err_file.path.shellescape}")
      output = File.read(out_file.path)
      error = File.read(err_file.path)

      if error.include?("server version is too old for client") ||
         (output.empty? && error.empty? && client && outdated_server?(client))
        raise OLD_SERVER_MSG
      end

      $stderr.write(error) unless error.empty?
      output
    ensure
      out_file&.close!
      err_file&.close!
    end

    # Whether +client+ is from 3.2 to 3.5a and talks to a server older than 3.2
    def self.outdated_server?(client)
      match = probe("#{client} -V").match(/ (\d+)\.(\d+)/)
      return false unless match

      version = [match[1].to_i, match[2].to_i]
      return false unless (version <=> [3, 2]) >= 0 &&
                          (version <=> [3, 6]).negative?

      server = probe("#{client} display-message -p '\#{version}'")
      match = server.match(/\A(\d+)\.(\d+)/)
      return false unless match

      ([match[1].to_i, match[2].to_i] <=> [3, 2]).negative?
    end

    def self.probe(command)
      file = Tempfile.new("tmuxinator-version")
      file.close
      system("#{command} > #{file.path.shellescape} 2> /dev/null")
      File.read(file.path)
    ensure
      file&.close!
    end
    private_class_method :probe

    # Line breaks, which end a YAML comment, and other characters that YAML
    # does not accept as they are
    YAML_UNWRITABLE =
      /[\x00-\x08\x0A-\x1F\x7F-\u009F\u2028\u2029\uFFFE\uFFFF]/.freeze
    # The value as written after "key: " in a project file, quoted only when
    # YAML or ERB would otherwise read it as something else
    def self.yaml_value(value)
      text = value.to_s.dup.force_encoding(Encoding::UTF_8)
      return value unless text.valid_encoding? && !yaml_plain?(text)

      # "\x3c" is "<", so that ERB finds no tag in the value. The template's
      # other values are not UTF-8 in every locale: keep the value's encoding.
      quoted = text.to_json.gsub("<") { "\\x3c" }.
               gsub(YAML_UNWRITABLE) { |char| format("\\u%04x", char.ord) }
      quoted.force_encoding(value.to_s.encoding)
    end

    # The value as written in a comment of a project file, which ERB reads too.
    # In a value that is not UTF-8, only ASCII control characters, line breaks
    # among them, and "<%" are changed.
    def self.yaml_comment(value)
      text = value.to_s.dup.force_encoding(Encoding::UTF_8)
      unwritable = YAML_UNWRITABLE
      unless text.valid_encoding?
        text = text.b
        unwritable = /[\x00-\x08\x0A-\x1F\x7F]/n
      end
      text.gsub(unwritable, " ").gsub("<%", "< %").
        force_encoding(value.to_s.encoding)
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

      # Spaces at either end are part of the name
      `tmux display-message -p "#S"`.chomp
    end
  end
end
