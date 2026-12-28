# frozen_string_literal: true

module Tmuxinator
  module Hooks
    module_function

    def commands_from(project, hook_name)
      hook_config = project.yaml[hook_name]
      if hook_config.is_a?(Array)
        # One per line, as ";" can not follow "&", a line break or a comment
        hook_config.join("\n")
      else
        hook_config
      end
    end
  end
end
