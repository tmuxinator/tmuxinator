# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

describe "stop-all with stderr closed" do
  it "stops a project on its own server when the default server is missing" do
    Dir.mktmpdir do |dir|
      tmux = File.join(dir, "tmux")
      File.write(tmux, <<~SH)
        #!/bin/sh
        case "$*" in
          '-V') echo 'tmux 3.8a' ;;
          'list-sessions '*) echo 'no server running' >&2; exit 1 ;;
          '-L other list-sessions -F \#{pid} #S') echo '202 far' ;;
          '-L other ls') echo 'far: 1 windows' ;;
          '-L other display-message -p \#{version}') echo '3.8a' ;;
          '-L other kill-session -t far') echo "$*" >> kills ;;
          *) exit 1 ;;
        esac
      SH
      File.chmod(0o755, tmux)
      File.write(File.join(dir, "far.yml"), <<~YAML)
        name: far
        socket_name: other
        windows:
          - editor: vim
      YAML
      log = File.join(dir, "kills")
      File.write(log, "")

      env = {
        "PATH" => "#{dir}:#{ENV['PATH']}",
        "HOME" => dir,
        "TMUXINATOR_CONFIG" => dir,
        "TMUX" => nil,
      }
      bin = File.expand_path("../../../bin/tmuxinator", __dir__)
      _, status = Open3.capture2(env, RbConfig.ruby, bin, "stop-all", "-y",
                                 chdir: dir, err: :close)

      expect(status.exitstatus).to eq(0)
      expect(File.read(log)).to eq("-L other kill-session -t far\n")
    end
  end
end
