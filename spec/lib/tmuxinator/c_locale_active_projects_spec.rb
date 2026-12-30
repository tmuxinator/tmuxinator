# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "shellwords"
require "tmpdir"

describe "active projects in the C locale" do
  def run_cli(*args, side: false)
    Dir.mktmpdir("tmuxinator projects") do |dir|
      tmux = File.join(dir, "tmux")
      log = File.join(dir, "kills")
      File.write(log, "")
      default = side ? ["lobby"] : %w[café shop zoo]
      default_with_pid = default.map { |name| "101 #{name}" }.shelljoin
      File.binwrite(tmux, <<~SH)
        #!/bin/sh
        case "$*" in
          '-V') echo 'tmux 2.1' ;;
          'list-sessions -F #S') printf '%s\\n' #{default.shelljoin} ;;
          'list-sessions -F \#{pid} #S') printf '%s\\n' #{default_with_pid} ;;
          '-L side list-sessions -F #S') printf '%s\\n' 'café' shop ;;
          '-L side list-sessions -F \#{pid} #S')
            printf '%s\\n' '202 café' '202 shop' ;;
          'ls'|'-u ls') printf '%s: 1 windows\\n' 'café' shop zoo ;;
          "display-message -p #S") printf '%s\\n' 'café' ;;
          'kill-session '*) printf '%s\\n' "$3" >> "$TMPDIR/kills" ;;
        esac
      SH
      File.chmod(0o755, tmux)

      # Files that are not named like a session are stopped in this order, but
      # the session of the project in the first one is the current one
      { "cafe" => "café", "my-zoo" => "zoo", "shop" => "shop",
        "closed" => "closed" }.each do |file, name|
        config = "name: #{name}\nwindows:\n  - editor: vim\n"
        config += "socket_name: side\n" if side && %w[cafe shop].include?(file)
        File.write(File.join(dir, "#{file}.yml"), config)
      end

      env = {
        "PATH" => "#{dir}:#{ENV['PATH']}",
        "HOME" => dir,
        "TMPDIR" => dir,
        "TMUXINATOR_CONFIG" => dir,
        "TMUX" => "stub",
        "LANG" => "C",
        "LC_ALL" => "C",
      }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, bin, *args,
                                              chdir: dir)
      [stdout, stderr, status, File.read(log, encoding: "UTF-8")]
    end
  end

  it "lists the running projects on the default server" do
    stdout, stderr, status = run_cli("list", "--active", "-n")

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).to eq("tmuxinator projects:\ncafe\nmy-zoo\nshop\n")
  end

  it "stops the running projects, the one of the current session last" do
    _, stderr, status, kills = run_cli("stop-all", "-y")

    expect(status.exitstatus).to eq(0), stderr
    expect(kills).to eq("shop\nzoo\ncafé\n")
  end

  it "lists the running projects on their own server" do
    stdout, stderr, status = run_cli("list", "--active", "-n", side: true)

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).to eq("tmuxinator projects:\ncafe\nshop\n")
  end
end
