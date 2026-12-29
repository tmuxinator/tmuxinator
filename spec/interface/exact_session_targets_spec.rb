# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"
require "yaml"

describe "exact tmux session targets" do
  let(:dir) { Dir.mktmpdir }
  let(:socket) { "exact-#{Process.pid}" }

  before do
    skip "tmux is not installed" unless Tmuxinator::Doctor.installed?

    File.write(
      File.join(dir, "shop.yml"),
      YAML.dump(
        "name" => "shop",
        "root" => dir,
        "attach" => false,
        "tmux_options" => "-L #{socket}",
        "on_project_stop" => "tmux -L #{socket} kill-session -t shop",
        "windows" => [{ "w" => "sleep 60" }]
      )
    )
  end

  after do
    tmux("kill-server")
    FileUtils.remove_entry(dir)
  end

  def isolated_env
    {
      "HOME" => dir,
      "TMUX_TMPDIR" => dir,
      "TMUX" => nil,
      "XDG_CONFIG_HOME" => nil,
      "TMUXINATOR_CONFIG" => dir,
    }
  end

  def tmux(*args)
    Open3.capture3(isolated_env, "tmux", "-L", socket, *args)
  end

  def tmuxinator(*args)
    bin = File.expand_path("../../bin/tmuxinator", __dir__)
    Open3.capture3(isolated_env, RbConfig.ruby, bin, *args)
  end

  def sessions
    tmux("ls", "-F", "\#S").first.split("\n")
  end

  def windows(session)
    tmux("list-windows", "-t", "=#{session}", "-F", "\#W").first.split("\n")
  end

  it "starts shop without changing shop-prod" do
    tmux("new-session", "-d", "-s", "shop-prod", "-n", "keep")

    _stdout, stderr, status = tmuxinator("start", "shop")

    expect(status.exitstatus).to eq(0), stderr
    expect(sessions).to include("shop", "shop-prod")
    expect(windows("shop-prod")).to eq(["keep"])
  end

  it "stops shop without killing shop-prod when the hook already ended shop" do
    tmux("new-session", "-d", "-s", "shop-prod", "-n", "keep")
    tmuxinator("start", "shop")
    expect(sessions).to include("shop", "shop-prod")

    _stdout, stderr, status = tmuxinator("stop", "shop")

    expect(status.exitstatus).to eq(0), stderr
    expect(sessions).to eq(["shop-prod"])
    expect(windows("shop-prod")).to eq(["keep"])
  end

  it "writes exact session targets for start" do
    stdout, stderr, status = tmuxinator("debug", "shop")

    expect(status.exitstatus).to eq(0), stderr
    expect(stdout).to include("new-window")
    expect(stdout).to include("-t \\=shop:")
    expect(stdout).not_to match(/-t shop:/)
  end
end
