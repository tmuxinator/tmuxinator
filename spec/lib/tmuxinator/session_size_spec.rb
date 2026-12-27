# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

describe "the size of a new session" do
  let(:project) do
    Tmuxinator::Project.new(
      { "name" => "sized", "root" => "/", "windows" => [{ "editor" => nil }] },
      **options
    )
  end
  let(:options) { {} }
  let(:version) { 3.5 }
  let(:client) { "50 200" }
  let(:server_options) do
    ["default-size 80x24", "status on", "window-size latest"]
  end

  before do
    allow(Tmuxinator::Config).to receive(:version).and_return(version)
    allow_any_instance_of(Tmuxinator::Project).
      to receive(:tmux_has_session?).and_return(!!options[:append])
    allow(project).to receive(:extract_tmux_config).and_return({})
  end

  # Run the script as if inside tmux, with a "tmux" that only records its
  # arguments and answers the questions about the client and the options
  def tmux_calls
    Dir.mktmpdir do |dir|
      File.write("#{dir}/tmux", <<~SH, perm: 0o755)
        #!/bin/sh
        echo "$*" >> "#{dir}/calls"
        case "$*" in
          display-message*) echo "#{client}" ;;
          *show-options*) printf '%s\\n' '#{server_options.join("' '")}' ;;
        esac
      SH
      env = { "PATH" => "#{dir}:#{ENV['PATH']}", "TMUX" => "fake" }
      system(env, "/bin/sh", "-c", project.render, exception: true)
      File.readlines("#{dir}/calls", chomp: true)
    end
  end

  def new_session
    tmux_calls.grep(/\Anew-session/).first
  end

  let(:unsized) { "new-session -d -s sized -n editor" }

  it "is that of the client, less the status line" do
    expect(new_session).to eq "#{unsized} -x 200 -y 49"
  end

  it "does not keep the size as the default size of the session" do
    expect(tmux_calls).to include "set-option -u -t sized default-size"
  end

  context "without a status line" do
    let(:server_options) { ["status off"] }

    it "uses the whole height" do
      expect(new_session).to eq "#{unsized} -x 200 -y 50"
    end
  end

  context "with a status line of two rows" do
    let(:server_options) { ["status 2"] }

    it "takes both rows off the height" do
      expect(new_session).to eq "#{unsized} -x 200 -y 48"
    end
  end

  context "with a default size wider than the terminal" do
    # tmux 2.9 quotes the value
    let(:server_options) { ['default-size "300x40"', "status on"] }

    it "never gives a smaller size than tmux would use" do
      expect(new_session).to eq "#{unsized} -x 300 -y 49"
    end
  end

  shared_examples "a session of the size tmux chooses" do
    it "gives no size and leaves the default size alone" do
      calls = tmux_calls

      expect(calls).to include unsized
      expect(calls.grep(/default-size/)).to be_empty
    end
  end

  context "with a terminal no larger than 80x24" do
    let(:client) { "24 80" }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "with a terminal of unknown size" do
    let(:client) { "0 0" }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "without a client" do
    let(:client) { " " }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "with window-size manual" do
    let(:server_options) { ["status on", "window-size manual"] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "when the options cannot be read" do
    let(:server_options) { [""] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "with tmux 2.8" do
    let(:version) { 2.8 }

    it "gives the size, and has no default size to unset" do
      calls = tmux_calls

      expect(calls).to include "#{unsized} -x 200 -y 49"
      expect(calls.grep(/set-option/)).to be_empty
    end
  end

  context "with tmux 2.5, which applies layouts again on resize" do
    let(:version) { 2.5 }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "when appending" do
    let(:options) { { append: true } }

    before do
      allow(project).to receive(:current_session_name).and_return("sized")
      allow(project).to receive(:current_pane).and_return(nil)
    end

    it "does not look for the size of the terminal" do
      expect(project.render).not_to include "tmuxinator_size"
    end
  end
end
