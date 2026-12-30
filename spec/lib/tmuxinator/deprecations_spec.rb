# frozen_string_literal: true

require "spec_helper"

describe Tmuxinator::Deprecations do
  # Project defines most of these methods again, so use the module on its own
  let(:settings) do
    Struct.new(:yaml) { include Tmuxinator::Deprecations }
  end

  %w[rvm rbenv pre_tab cli_args pre post].each do |option|
    it "#{option}? gives the value of the #{option} option" do
      set = settings.new({ option => "value" })
      unset = settings.new({})

      expect(set.public_send("#{option}?")).to eq "value"
      expect(unset.public_send("#{option}?")).to be_nil
    end
  end
end
