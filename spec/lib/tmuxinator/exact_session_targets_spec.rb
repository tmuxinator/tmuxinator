# frozen_string_literal: true

require "spec_helper"

describe "exact tmux session targets" do
  def project_named(name, version, **yaml)
    allow(Tmuxinator::Config).to receive_messages(version: version)
    Tmuxinator::Project.new(
      {
        "name" => name,
        "windows" => [{ "w" => "echo #{name}" }],
      }.merge(yaml)
    )
  end

  describe "on tmux 2.1 and later" do
    let(:project) { project_named("shop", 3.5) }

    it "targets the session exactly when starting" do
      allow(project).to receive_messages(tmux_has_session?: false)
      script = project.render

      expect(script).to include("-k -t \\=shop:0")
      expect(script).to include("send-keys -t \\=shop:0")
      expect(script).to include("attach-session -t \\=shop:")
      expect(script).not_to include("-k -t shop:0")
    end

    it "kills only that session, and only if it is still there" do
      allow(project).to receive_messages(tmux_has_session?: true)
      script = project.kill

      expect(script).to include("has-session -t \\=shop:")
      expect(script).to include("kill-session -t \\=shop:")
      expect(script).not_to include("kill-session -t shop")
    end
  end

  describe "on tmux before 2.1" do
    let(:project) { project_named("shop", 1.8) }

    it "targets the session by name as before" do
      allow(project).to receive_messages(tmux_has_session?: false)
      script = project.render

      expect(script).to include("-k -t shop:0")
      expect(script).to include("send-keys -t shop:0")
      expect(script).to include("attach-session -t shop")
      expect(script).not_to include("=shop")
    end

    it "kills the session by name as before" do
      allow(project).to receive_messages(tmux_has_session?: true)
      script = project.kill

      expect(script).to include("has-session -t shop")
      expect(script).to include("kill-session -t shop")
      expect(script).not_to include("=shop")
    end
  end
end
