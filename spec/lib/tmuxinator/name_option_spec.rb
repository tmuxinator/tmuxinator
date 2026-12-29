# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Cli, "session name option" do
  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) { example.run }
    end
  end

  before do
    config = <<~YAML
      name: web
      windows:
        - one: echo
    YAML
    configs = File.expand_path("configs")
    FileUtils.mkdir_p(configs)
    File.write(File.join(configs, "web.yml"), config)
    File.write(".tmuxinator.yml", config)
    allow(Tmuxinator::Config).to receive_messages(environment: configs,
                                                  version: 3.5)
    expect(Kernel).not_to receive(:exec)
  end

  [%w[start web], %w[stop web], %w[debug web], %w[local]].each do |command|
    next_option = if command.first == "stop"
                    "--suppress-tmux-version-warning"
                  else
                    "--no-attach"
                  end
    flags = [["-n"], ["-n", next_option], ["-nstaging"], ["--name="],
             ["--name"], ["-n", ""]]

    flags.each do |options|
      it "rejects #{command.join(' ')} with #{options.inspect}" do
        out, err = capture_io do
          expect { described_class.bootstrap(command + options) }.
            to raise_error(SystemExit) { |e| expect(e.status).to eq 1 }
        end

        expect(out).to be_empty
        expect(err).to eq "No value provided for option '--name'\n"
      end
    end
  end

  [["-n"], ["-n", ""]].each do |options|
    it "ignores #{options.inspect} with --append" do
      allow_any_instance_of(Tmuxinator::Project).
        to receive_messages(tmux_has_session?: true, extract_tmux_config: {},
                            current_session_name: "here")
      out, err = capture_io do
        expect { described_class.bootstrap(%w[debug web --append] + options) }.
          not_to raise_error
      end

      expect(out).to include("new-window")
      expect(err).to be_empty
    end
  end

  it "uses the project's own name after --no-name" do
    allow_any_instance_of(Tmuxinator::Project).
      to receive_messages(tmux_has_session?: false, extract_tmux_config: {})
    out, = capture_io do
      described_class.bootstrap(%w[debug web -n staging --no-name])
    end

    expect(out).to match(/new-session -d -s web\b/)
  end

  it "prints a script for the supplied session name" do
    allow_any_instance_of(Tmuxinator::Project).
      to receive_messages(tmux_has_session?: false, extract_tmux_config: {})
    out, err = capture_io do
      expect { described_class.bootstrap(%w[debug web -n staging]) }.
        not_to raise_error
    end

    expect(out).to match(/new-session -d -s staging\b/)
    expect(err).to be_empty
  end
end
