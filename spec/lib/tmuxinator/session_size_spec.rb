# frozen_string_literal: true

require "spec_helper"

describe "the size of a new session" do
  let(:project) do
    Tmuxinator::Project.new(
      { "name" => "sized", "root" => "/", "windows" => [{ "editor" => nil }] },
      **options
    )
  end
  let(:options) { {} }
  let(:version) { 3.5 }
  let(:winsize) { [50, 200] }
  let(:console) { instance_double(IO, winsize: winsize) }
  let(:tmux_env) { nil }
  let(:server_options) do
    [
      "base-index 0", "pane-base-index 0",
      "status on", "default-size 80x24", "window-size latest",
    ]
  end
  let(:unsized) { "tmux new-session -d -s sized -n editor" }

  before do
    allow(Tmuxinator::Config).to receive(:version).and_return(version)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("TMUX").and_return(tmux_env)
    allow(IO).to receive(:console).and_return(console)
    allow_any_instance_of(Tmuxinator::Project).
      to receive(:tmux_has_session?).and_return(!!options[:append])
    allow(project).to receive(:show_tmux_options).
      and_return("printf '%s\\n' '#{server_options.join("' '")}'")
  end

  def new_session
    project.render[/^ *(tmux new-session.*?) \|\| .*$/, 1]
  end

  shared_examples "a session of the size" do |size|
    it "gives new-session #{size}" do
      expect(new_session).to eq "#{unsized} #{size}"
    end
  end

  shared_examples "a session of the size tmux chooses" do
    it "gives new-session no size" do
      expect(new_session).to eq unsized
    end
  end

  context "in a large terminal" do
    it_behaves_like "a session of the size", "-x 200 -y 49"

    it "sets nothing else in the script" do
      expect(project.render).not_to include("default-size")
    end
  end

  context "without a status line" do
    let(:server_options) { ["status off"] }

    it_behaves_like "a session of the size", "-x 200 -y 50"
  end

  context "with a status line of five rows" do
    let(:server_options) { ["status 5"] }

    it_behaves_like "a session of the size", "-x 200 -y 45"
  end

  context "with tmux 2.8, which has neither size option" do
    let(:version) { 2.8 }
    let(:server_options) { ["status on"] }

    it_behaves_like "a session of the size", "-x 200 -y 49"
  end

  context "in a wide, short terminal" do
    let(:winsize) { [20, 200] }

    it_behaves_like "a session of the size", "-x 200 -y 24"
  end

  context "in a tall, narrow terminal" do
    let(:winsize) { [60, 70] }

    it_behaves_like "a session of the size", "-x 80 -y 59"
  end

  context "in a terminal no larger than 80x24 and the status line" do
    let(:winsize) { [25, 80] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "in a terminal of unknown size" do
    let(:winsize) { [0, 0] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "without a terminal" do
    let(:console) { nil }

    it_behaves_like "a session of the size tmux chooses"
  end

  [Errno::ENOTTY, Errno::ENXIO, Errno::EBADF, IOError].each do |error|
    context "when reading the size raises #{error}" do
      before { allow(console).to receive(:winsize).and_raise(error) }

      it_behaves_like "a session of the size tmux chooses"
    end
  end

  context "inside tmux" do
    let(:tmux_env) { "/tmp/tmux-1000/default,1,0" }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "with an empty TMUX" do
    let(:tmux_env) { "" }

    it_behaves_like "a session of the size", "-x 200 -y 49"
  end

  context "with a default size of the user's own" do
    let(:server_options) { ["status on", "default-size 300x100"] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "with the quoted default size of tmux 2.9" do
    let(:server_options) { ["status on", 'default-size "80x24"'] }

    it_behaves_like "a session of the size", "-x 200 -y 49"
  end

  context "with window-size manual" do
    let(:server_options) { ["status on", "window-size manual"] }

    it_behaves_like "a session of the size tmux chooses"
  end

  context "when the options cannot be read" do
    let(:server_options) { [""] }

    it_behaves_like "a session of the size tmux chooses"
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

    it "gives no size" do
      expect(project.tmux_new_session_size).to be_nil
    end
  end

  context "when another option is not valid UTF-8" do
    before do
      allow(project).to receive(:show_tmux_options).
        and_return("printf 'status on\\nstatus-left \\377\\n'")
    end

    it_behaves_like "a session of the size", "-x 200 -y 49"
  end

  describe "show_tmux_options" do
    before { allow(project).to receive(:show_tmux_options).and_call_original }

    it "lists all global options, then asks for the indexes" do
      expect(project.show_tmux_options).to eq(
        "tmux start-server\\; " \
        "show-option -g\\; " \
        "show-window-option -g\\; " \
        "show-option -g base-index\\; " \
        "show-window-option -g pane-base-index\\;"
      )
    end
  end
end
