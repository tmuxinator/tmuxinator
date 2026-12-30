# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Project do
  it "refuses to both force attach and force detach" do
    yaml = { "name" => "shop", "windows" => [{ "editor" => "vim" }] }

    expect do
      described_class.new(yaml, force_attach: true, force_detach: true)
    end.to raise_error("Cannot force_attach and force_detach at the same time")
  end
end
