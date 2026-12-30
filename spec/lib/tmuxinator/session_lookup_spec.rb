# frozen_string_literal: true

require "spec_helper"

describe "looking up running sessions" do
  describe "Tmuxinator::Config.active_sessions" do
    # In the C locale, what tmux prints is read as US-ASCII
    it "reads UTF-8 names, and turns other bytes into NUL" do
      list = "shop\ncaf\xC3\xA9\nbad\xFF\n".dup.
             force_encoding(Encoding::US_ASCII)
      allow(Tmuxinator::Util).to receive(:read_tmux).and_return([list, nil])

      expect(Tmuxinator::Config.active_sessions).
        to eq ["shop", "caf\u00E9", "bad\0"]
    end
  end

  describe "Tmuxinator::Project.active" do
    around do |example|
      Dir.mktmpdir do |dir|
        @dir = dir
        example.run
      end
    end

    before do
      # A file with ERB is not rendered, so only its name can match a session
      File.write(File.join(@dir, "my$app.yml"), "name: <%= 'my$app' %>\n")
      allow(Tmuxinator::Config).to receive(:environment).and_return(@dir)
    end

    # tmux 3.2 to 3.4 put a backslash before "$" in a session name
    {
      3.1 => "my$app",
      3.3 => "my\\$app",
      3.5 => "my$app",
    }.each do |version, session|
      it "finds the session that tmux #{version} stores for a file name" do
        allow(Tmuxinator::Config).to receive_messages(
          server_version: version, active_sessions: [session]
        )

        expect(Tmuxinator::Project.active).to eq [["my$app", session]]
      end
    end
  end
end
