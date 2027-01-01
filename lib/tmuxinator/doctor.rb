# frozen_string_literal: true

module Tmuxinator
  class Doctor
    class << self
      def editor?
        # The shell splits $EDITOR into words, so a blank one names no editor
        !ENV["EDITOR"].to_s.b.strip.empty?
      end

      def installed?
        Kernel.system("type tmux > /dev/null 2>&1")
      end

      def shell?
        !ENV["SHELL"].nil? && !ENV["SHELL"].empty?
      end
    end
  end
end
