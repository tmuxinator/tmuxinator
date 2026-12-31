# frozen_string_literal: true

require "pry"
require "simplecov"
require "tmpdir"

SimpleCov.start do
  if ENV["CI"]
    formatter SimpleCov::Formatter::SimpleFormatter
  else
    formatter SimpleCov::Formatter::MultiFormatter.new(
      [
        SimpleCov::Formatter::HTMLFormatter,
        SimpleCov::Formatter::SimpleFormatter,
      ]
    )
  end

  add_filter "vendor/cache"
end

require "tmuxinator"
require "factory_bot"

# Child Ruby processes still need gems installed under the original HOME.
ENV["GEM_PATH"] ||= Gem.path.join(File::PATH_SEPARATOR)

# The CLI specs write test.yml in both the project and temporary directories.
spec_dir = Dir.mktmpdir
ENV["HOME"] = spec_dir
ENV["TMPDIR"] = spec_dir
ENV.delete("TMUXINATOR_CONFIG")
ENV.delete("XDG_CONFIG_HOME")

ENV.delete("TMUX")
ENV["TMUX_TMPDIR"] = spec_dir

FactoryBot.find_definitions

# Custom Matchers
require_relative "matchers/pane_matcher"

RSpec.configure do |config|
  config.order = "random"

  config.after(:suite) { FileUtils.remove_entry(spec_dir) }

  config.around(:example, :in_tmpdir) do |example|
    Dir.chdir(spec_dir) { example.run }
  end

  # The size of the terminal running the specs must not change a script
  config.before { allow(IO).to receive(:console).and_return(nil) }
end

# Copied from minitest.
def capture_io
  require "stringio"

  captured_stdout = StringIO.new
  captured_stderr = StringIO.new

  orig_stdout = $stdout
  orig_stderr = $stderr

  $stdout = captured_stdout
  $stderr = captured_stderr

  yield

  [captured_stdout.string, captured_stderr.string]
ensure
  $stdout = orig_stdout
  $stderr = orig_stderr
end

def mkdir_with_invalid_encoding(prefix, suffix = "")
  directory = "#{prefix}\xFF#{suffix}".force_encoding(Encoding::UTF_8)
  Dir.mkdir(directory.b)
  directory
rescue Errno::EILSEQ
  # APFS requires UTF-8 filenames, so give valid bytes the wrong encoding.
  directory = "#{prefix}é#{suffix}".force_encoding(Encoding::US_ASCII)
  Dir.mkdir(directory.b)
  directory
end

def tmux_config(options = {})
  standard_options = [
    "assume-paste-time 1",
    "bell-action any",
    "bell-on-alert off",
  ]

  if base_index = options.fetch(:base_index, 1)
    standard_options << "base-index #{base_index}"
  end

  if pane_base_index = options.fetch(:pane_base_index, 1)
    standard_options << "pane-base-index #{pane_base_index}"
  end

  "echo '#{standard_options.join("\n")}'"
end
