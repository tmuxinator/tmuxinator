# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Util do
  let(:util) { Object.new.extend(Tmuxinator::Util) }

  describe "#current_session_name" do
    def with_env(key, value)
      had_key = ENV.key?(key)
      original = ENV[key]
      if value.nil?
        ENV.delete(key)
      else
        ENV[key] = value
      end
      yield
    ensure
      if had_key
        ENV[key] = original
      else
        ENV.delete(key)
      end
    end

    context "when TMUX is not set" do
      it "returns an empty string without invoking the shell" do
        with_env("TMUX", nil) do
          expect(util).not_to receive(:`)
          expect(util.current_session_name).to eq("")
        end
      end
    end

    context "when TMUX is set" do
      it "returns the current tmux session name" do
        with_env("TMUX", "/tmp/tmux-1000/default,1,0") do
          expect(util).to receive(:`).
            with('tmux display-message -p "#S"').
            and_return("flash\n")

          expect(util.current_session_name).to eq("flash")
        end
      end

      it "keeps the spaces at either end of the name" do
        with_env("TMUX", "/tmp/tmux-1000/default,1,0") do
          allow(util).to receive(:`).and_return(" flash \n")

          expect(util.current_session_name).to eq(" flash ")
        end
      end
    end
  end

  describe ".capture" do
    it "returns what the command prints" do
      expect(described_class.capture("printf '%s\\n' 'base-index 0'")).
        to eq("base-index 0\n")
    end

    it "raises when tmux says the server is too old for the client" do
      command = "sh -c 'echo server version is too old for client >&2'"

      expect { described_class.capture(command) }.
        to raise_error(Tmuxinator::Util::OLD_SERVER_MSG)
    end

    it "raises when a silent old server is older than the client" do
      allow(described_class).to receive(:probe).with("tmux -V").
        and_return("tmux 3.4\n")
      allow(described_class).to receive(:probe).
        with("tmux display-message -p '\#{version}'").
        and_return("3.1c\n")

      expect { described_class.capture("true", client: "tmux") }.
        to raise_error(Tmuxinator::Util::OLD_SERVER_MSG)
    end

    it "accepts the version of a current server" do
      allow(described_class).to receive(:probe).with("tmux -V").
        and_return("tmux 3.4\n")
      allow(described_class).to receive(:probe).
        with("tmux display-message -p '\#{version}'").
        and_return("3.4\n")

      expect(described_class.capture("true", client: "tmux")).to eq("")
    end
  end
end
