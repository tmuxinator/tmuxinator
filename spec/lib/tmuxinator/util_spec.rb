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
          expect(described_class).not_to receive(:read_tmux)
          expect(util.current_session_name).to eq("")
        end
      end
    end

    context "when TMUX is set" do
      it "returns the current tmux session name" do
        with_env("TMUX", "/tmp/tmux-1000/default,1,0") do
          expect(described_class).to receive(:read_tmux).
            with('tmux display-message -p "#S"').
            and_return(["flash\n"])

          expect(util.current_session_name).to eq("flash")
        end
      end

      it "keeps the spaces at either end of the name" do
        with_env("TMUX", "/tmp/tmux-1000/default,1,0") do
          allow(described_class).to receive(:read_tmux).
            and_return([" flash \n"])

          expect(util.current_session_name).to eq(" flash ")
        end
      end
    end
  end

  describe ".query_tmux" do
    it "returns the output, the status and what is written to stderr" do
      command = "echo one; echo oops >&2; exit 3"

      output, status, errors = described_class.query_tmux(command)

      expect(output).to eq("one\n")
      expect(status.exitstatus).to eq(3)
      expect(errors).to eq("oops\n")
    end

    it "shows nothing and carries on where the server is too old" do
      command = "echo '#{described_class::TOO_OLD_SERVER}' >&2; exit 1"

      expect { described_class.query_tmux(command) }.
        not_to output.to_stderr_from_any_process
    end
  end

  describe ".read_tmux" do
    def read(command, **options)
      described_class.read_tmux(command, **options)
    end

    it "returns the output and the status" do
      output, status = read("echo one; echo two; exit 3")

      expect(output).to eq("one\ntwo\n")
      expect(status.exitstatus).to eq(3)
    end

    # "command" is a builtin of the shell, and Ruby would look for a program
    it "runs a single string with a shell, as backticks did here" do
      output, status = read("command echo hi")

      expect(output).to eq("hi\n")
      expect(status.success?).to be true
    end

    it "runs several arguments without a shell" do
      words = ["$HOME; echo no", "a  b"]
      output, = described_class.read_tmux("printf", "[%s]", *words)

      expect(output).to eq("[$HOME; echo no][a  b]")
    end

    it "does not wait for what keeps the output open" do
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      output, = read("sleep 30 & echo $!")

      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).
        to be < 10
      Process.kill(:TERM, output.to_i)
    end

    it "passes stderr on" do
      expect { read("echo oops >&2") }.
        to output("oops\n").to_stderr_from_any_process
    end

    it "drops stderr when asked to" do
      expect { read("echo oops >&2", quiet: true) }.
        not_to output.to_stderr_from_any_process
    end

    context "when tmux says that the server is too old" do
      let(:error) { "server version is too old for client" }

      # A tmux command that answers "-V" with +version+
      def read_old_server(version)
        read("echo '#{error}' >&2", tmux: "echo '#{version}' #", quiet: true)
      end

      [
        "tmux 3.2", "tmux 3.2a", "tmux 3.4", "tmux 3.5a", "tmux next-3.5",
        "tmux openbsd-7.6", ""
      ].each do |version|
        it "stops when the client is #{version.inspect}" do
          message = format(described_class::OLD_SERVER_MSG,
                           "echo '#{version}' #")

          expect do
            expect { read_old_server(version) }.to raise_error(SystemExit)
          end.to output("#{message}\n").to_stderr
        end
      end

      [
        "tmux 2.9a", "tmux 3.1c", "tmux 3.6", "tmux 3.8a", "tmux next-3.6",
        "tmux master"
      ].each do |version|
        it "carries on when the client is #{version.inspect}" do
          expect { read_old_server(version) }.
            not_to output.to_stderr_from_any_process
        end
      end

      it "still passes the message on" do
        expect do
          read("echo '#{error}' >&2", tmux: "echo 'tmux 3.8a' #")
        end.to output("#{error}\n").to_stderr_from_any_process
      end
    end
  end
end
