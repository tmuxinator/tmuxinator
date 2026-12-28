# frozen_string_literal: true

require "spec_helper"
require "open3"

describe Tmuxinator::Hooks do
  describe "#commands_from" do
    let(:project) { FactoryBot.build(:project) }
    let(:hook_name) { "generic_hook" }

    context "config value is string" do
      before { project.yaml[hook_name] = "echo 'on hook'" }

      it "returns the string" do
        expect(subject.commands_from(project, hook_name)).
          to eq("echo 'on hook'")
      end
    end

    context "config value is Array" do
      before do
        project.yaml[hook_name] = [
          "echo 'on hook'",
          "echo 'another command here'"
        ]
      end

      it "puts each command on its own line" do
        expect(subject.commands_from(project, hook_name)).
          to eq("echo 'on hook'\necho 'another command here'")
      end
    end

    context "commands that a following ; would break" do
      before do
        project.yaml[hook_name] = [
          "true &",
          "echo one # a comment",
          "echo two\n",
          "echo three"
        ]
      end

      it "runs all of them" do
        commands = subject.commands_from(project, hook_name)
        stdout, stderr, = Open3.capture3("/bin/sh", "-c", commands)

        expect(stderr).to eq ""
        expect(stdout).to eq "one\ntwo\nthree\n"
      end
    end
  end
end
