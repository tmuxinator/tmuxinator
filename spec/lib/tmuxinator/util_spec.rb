# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Util do
  let(:util) { Object.new.extend(Tmuxinator::Util) }

  describe "#current_session_name" do
    def with_env(key, value)
      original = ENV[key]
      # Assigning nil removes the variable
      ENV[key] = value
      yield
    ensure
      ENV[key] = original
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

      [0, 1].each do |code|
        it "stops when tmux exits with #{code}" do
          message = format(described_class::OLD_SERVER_MSG, "tmux -L a")

          expect do
            expect do
              read("echo '#{error}' >&2; exit #{code}",
                   tmux: "tmux -L a", quiet: true)
            end.to raise_error(SystemExit)
          end.to output("#{message}\n").to_stderr
        end
      end
    end
  end

  describe ".read_tmux with stderr closed" do
    it "returns the output and status when forwarding ordinary stderr fails" do
      stderr = STDERR # rubocop:disable Style/GlobalStdStream
      expect(stderr).to receive(:write).with("oops\n").and_raise(Errno::EPIPE)
      command = "echo one; echo oops >&2; exit 3"

      output, status = described_class.read_tmux(command)

      expect(output).to eq("one\n")
      expect(status.exitstatus).to eq(3)
    end

    it "keeps the failure status when the server is too old" do
      allow(Kernel).to receive(:abort).and_raise(Errno::EPIPE)
      error = described_class::TOO_OLD_SERVER

      expect { described_class.read_tmux("echo '#{error}' >&2") }.
        to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
    end
  end

  describe ".exit!" do
    let(:util) { Object.new.extend(described_class) }

    it "keeps the failure status when stderr is closed" do
      allow(Kernel).to receive(:abort).and_raise(Errno::EPIPE)

      expect { util.exit!("boom") }.
        to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
    end
  end
end
