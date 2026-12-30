# frozen_string_literal: true

require "spec_helper"

describe "tmuxinator.gemspec" do
  let(:gemspec) do
    path = File.expand_path("../../tmuxinator.gemspec", __dir__)
    Gem::Specification.load(path)
  end

  it "has a description that differs from the summary" do
    expect(gemspec.description).not_to eq gemspec.summary
  end

  it "lists the specs as test files" do
    expect(gemspec.test_files).to include("spec/spec_helper.rb")
    expect(gemspec.test_files).to all start_with("spec/")
  end

  it "packages the license" do
    expect(gemspec.files).to include("LICENSE")
  end

  it "allows the 1.x releases of thor from 1.4" do
    thor = gemspec.runtime_dependencies.detect { |d| d.name == "thor" }

    ["1.4.0", "1.5.0"].each do |version|
      expect(thor.requirement).to be_satisfied_by(Gem::Version.new(version))
    end
    ["1.3.2", "2.0.0"].each do |version|
      expect(thor.requirement).not_to be_satisfied_by(Gem::Version.new(version))
    end
  end

  it "requires MFA of the owners who release it" do
    expect(gemspec.metadata).to include("rubygems_mfa_required" => "true")
  end
end
