# frozen_string_literal: true

require "spec_helper"

describe "the a_pane matcher" do
  let(:pane) { Tmuxinator::Pane.new(0, double, double, "vim") }

  def failing_with(message)
    raise_error(RSpec::Expectations::ExpectationNotMetError, message)
  end

  it "shows the expected and the actual commands" do
    expect { expect(pane).to be_a_pane.with_commands("ls") }.to failing_with(
      "Actual pane does not match expected\n  " \
      'Expected ["ls"] but has ["vim"]'
    )
  end

  it "also shows the expected attributes" do
    attributes = { index: 0 }

    expect do
      expect(pane).to be_a_pane.with(attributes).and_commands("ls")
    end.to failing_with(
      "Actual pane does not match expected\n  " \
      "Expected [\"ls\"] but has [\"vim\"]\n  " \
      "Expected pane to have #{attributes}"
    )
  end

  it "says that something else is not a pane" do
    expect { expect("vim").to be_a_pane }.
      to failing_with("Expected vim to be a Tmuxinator::Pane")
  end
end
