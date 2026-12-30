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

    # What a newer client says of a server too old to answer it, some with an
    # exit status of 0
    TOO_OLD_SERVER = "server version is too old for client"
    OLD_SERVER_MSG =
      "The running tmux server is older than the tmux client. Restart it by " \
      "running `%s kill-server` in this shell; this ends all sessions on " \
      "that server."

    # Runs a command that asks tmux something and returns what it prints and
    # its status. A single string is run by a shell, several arguments are run
    # without one. +tmux+ is the tmux command, with its options, that +command+
    # runs. +quiet+ drops stderr when true, or only matching errors when
    # given a regexp. Stops tmuxinator when the server is too old for the
    # client to read: the missing answer would pass for "no sessions".
    def self.read_tmux(*command, tmux: "tmux", quiet: false)
      output, errors, status = run_to_files(*command)
      if errors.include?(TOO_OLD_SERVER)
        abort_with(format(OLD_SERVER_MSG, tmux))
      end

      quiet = quiet.match?(errors) if quiet.is_a?(Regexp)
      write_tmux_errors(errors) unless quiet
      [output, status]
    end

    def self.write_tmux_errors(errors)
      # To the descriptor that tmux itself would have written to
      STDERR.write(errors) # rubocop:disable Style/GlobalStdStream
    rescue Errno::EPIPE
      # No one can read the message when stderr is closed.
    end
    private_class_method :write_tmux_errors

    # Like read_tmux, for a question that tmuxinator can do without: it shows
    # nothing and never stops, and returns what is written to stderr too.
    def self.query_tmux(command)
      output, errors, status = run_to_files(command)
      [output, status, errors]
    end

    # What +tmux+, a tmux command, prints for "-V". It gets no input, as a
    # wrapper may wait for some.
    def self.version_output(tmux)
      run_to_files("#{tmux} -V", in: File::NULL).first
    end

    # The output goes to files, not pipes: a server older than 3.2 keeps the
    # pipe of a 3.2 to 3.5a client open, so reading it never ends
    # (tmux/tmux#2659).
    def self.run_to_files(*command, **redirects)
      # "system" runs a string without shell characters itself, which fails for
      # a "tmux_command" such as "command tmux". The second "sh" is the name
      # that the shell gives itself in its errors.
      command = [["/bin/sh", "sh"], "-c", *command] if command.size == 1

      Tempfile.create("tmuxinator") do |out|
        Tempfile.create("tmuxinator") do |err|
          system(*command, **redirects, out: out, err: err)
          status = $?
          [File.read(out.path), File.binread(err.path), status]
        end
      end
    end
    private_class_method :run_to_files

    # Prints the message to stderr and ends with a failure, also when stderr is
    # closed: Thor would report the EPIPE as a success
    def self.abort_with(msg)
      Kernel.abort(msg)
    rescue Errno::EPIPE
      Kernel.exit(1)
    end

    def exit!(msg)
      Util.abort_with(msg)
    end

    def yes_no(condition)
      condition ? say("Yes", :green) : say("No", :red)
    end

    def current_session_name
      return "" unless ENV.key?("TMUX")

      # Spaces at either end are part of the name
      Util.read_tmux('tmux display-message -p "#S"').first.chomp
    end
  end
end
