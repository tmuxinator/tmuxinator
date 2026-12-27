# frozen_string_literal: true

require "bundler/gem_tasks"
require "rubocop/rake_task"
require "rspec/core/rake_task"
require_relative "tasks/changelog"

RuboCop::RakeTask.new
RSpec::Core::RakeTask.new(:unit) do |task|
  task.pattern = "spec/lib/**/*_spec.rb"
end

RSpec::Core::RakeTask.new(:interface) do |task|
  task.pattern = "spec/interface/**/*_spec.rb"
end

task lint: :rubocop

task test: ["lint", "unit", "interface"]

task default: :test

namespace :changelog do
  desc "Move changelog.d/ and Unreleased entries into a CHANGELOG.md section"
  task :release, [:version] do |_task, args|
    Changelog.new(__dir__).release(args[:version].to_s)
  rescue Changelog::Error => e
    abort e.message
  end
end
