# frozen_string_literal: true

require "spec_helper"

# The time of list --active and stop-all has to grow with the number of
# projects, not with its square, so the folders are not read once for each
describe "looking up many projects" do
  # How often the folders are read while running the block with +count+
  # projects, of which the first +running+ have a session
  def folder_reads(count, running:)
    Dir.mktmpdir do |dir|
      names = (1..count).map { |i| "p#{i}" }
      names.each do |name|
        File.write("#{dir}/#{name}.yml", "name: #{name}\nwindows:\n  - a:\n")
      end
      allow(Tmuxinator::Config).to receive_messages(
        directories: [dir], xdg: dir,
        active_sessions: names.first(running || count)
      )
      reads = 0
      allow(Tmuxinator::Config).to receive(:project_files).
        and_wrap_original do |original, directory|
          reads += 1
          original.call(directory)
        end
      yield
      reads
    end
  end

  before do
    allow(Tmuxinator::Config).to receive_messages(
      version: 3.8, server_version: 3.8
    )
    allow(Tmuxinator::Project).to receive(:current_session_name).and_return("")
  end

  it "does not read the folders for each project to find the active ones" do
    active = -> { Tmuxinator::Project.active }

    expect(folder_reads(20, running: 1, &active)).
      to eq(folder_reads(2, running: 1, &active))
  end

  it "does not read the folders for each project to stop them" do
    expect(Kernel).to receive(:system).exactly(22).times
    stop_all = -> { Tmuxinator::Project.stop_all }

    expect(folder_reads(20, running: nil, &stop_all)).
      to eq(folder_reads(2, running: nil, &stop_all))
  end
end
