module RedmineTaskWeight
  # Project settings tab: calculation mode and "apply to existing issues".
  module ProjectsHelperPatch
    def project_settings_tabs
      tabs = super
      if @project && @project.module_enabled?(:task_weight) &&
         User.current.allowed_to?({ controller: 'project_task_weight_settings', action: 'save' }, @project)
        tabs << {
          name: 'task_weight',
          action: :edit_project,
          partial: 'projects/settings/task_weight',
          label: :label_task_weight_settings
        }
      end
      tabs
    end
  end
end
