# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "shellwords"
require "tmpdir"

describe "session lookup in the C locale" do
  def debug(*sessions, name: "shop")
    Dir.mktmpdir("tmuxinator sessions") do |dir|
      tmux = File.join(dir, "tmux")
      lines = ["café: 1 windows", *sessions].shelljoin
      File.binwrite(tmux, <<~SH)
        #!/bin/sh
        case " $* " in
          *" -V "*) echo 'tmux 2.1' ;;
          *" ls "*|*" list-sessions "*) printf '%s\\n' #{lines} ;;
        esac
      SH
      File.chmod(0o755, tmux)

      File.write(File.join(dir, "shop.yml"), <<~YAML)
        name: "#{name}"
        windows:
          - editor: vim
      YAML

      env = {
        "PATH" => "#{dir}:#{ENV['PATH']}",
        "HOME" => dir,
        "TMPDIR" => dir,
        "TMUXINATOR_CONFIG" => dir,
        "LANG" => "C",
        "LC_ALL" => "C",
      }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      Open3.capture3(env, RbConfig.ruby, bin, "debug", "shop", chdir: dir)
    end
  end

  it "prints the new-session command for a missing ASCII session" do
    stdout, stderr, status = debug

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).to include("new-session -d -s shop")
  end

  it "finds an existing ASCII session listed after a non-ASCII session" do
    stdout, stderr, status = debug("shop: 1 windows")

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).not_to include("new-session")
  end

  it "does not take a non-ASCII session for one with question marks" do
    stdout, stderr, status = debug(name: "caf??")

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).to include("new-session")
  end
end
