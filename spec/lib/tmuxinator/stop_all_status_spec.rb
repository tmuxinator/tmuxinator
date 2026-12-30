# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

describe "stop-all exit status" do
  def stop_all(broken: false)
    Dir.mktmpdir do |dir|
      tmux = File.join(dir, "tmux")
      log = File.join(dir, "kills")
      File.write(log, "")
      sessions = broken ? "a b" : "a"
      File.write(tmux, <<~SH)
        #!/bin/sh
        case "$*" in
          '-V') echo 'tmux 3.8a' ;;
          'list-sessions -F #S') printf '%s\\n' #{sessions} ;;
          'ls') printf '%s: 1 windows\\n' #{sessions} ;;
          'display-message -p \#{version}') echo '3.8a' ;;
          'kill-session '*) printf '%s\\n' "$*" >> kills ;;
          *) exit 1 ;;
        esac
      SH
      File.chmod(0o755, tmux)
      File.write(File.join(dir, "a.yml"), <<~YAML)
        name: a
        windows:
          - editor: vim
      YAML
      File.write(File.join(dir, "b.yml"), "name: b\nwindows: vim\n") if broken

      env = {
        "PATH" => "#{dir}:#{ENV['PATH']}",
        "HOME" => dir,
        "TMUXINATOR_CONFIG" => dir,
        "TMUX" => nil,
      }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      _, stderr, status = Open3.capture3(
        env, RbConfig.ruby, bin, "stop-all", "-y", chdir: dir
      )
      [stderr, status.exitstatus, File.read(log)]
    end
  end

  it "stops the loadable project and exits with 1 if a project is skipped" do
    stderr, status, kills = stop_all(broken: true)

    expect(kills).to eq("kill-session -t a\n")
    expect(stderr).to include("Skipping b:")
    expect(status).to eq(1)
  end

  it "exits with 0 when all projects load" do
    stderr, status, kills = stop_all

    expect(kills).to eq("kill-session -t a\n")
    expect(stderr).to be_empty
    expect(status).to eq(0)
  end
end
