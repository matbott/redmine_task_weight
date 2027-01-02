module RedmineTaskWeight
  # Project settings tab: calculation mode and "apply to existing issues".
  #
  # Uses the alias chain pattern (project_settings_tabs_without_*) like
  # redmine_questions and redmineup_cms do: a plain include is silently
  # overwritten by whichever plugin chains this helper after ours.
  module ProjectsHelperPatch
    def self.included(base)
      return if base.method_defined?(:project_settings_tabs_without_task_weight)

      base.alias_method :project_settings_tabs_without_task_weight, :project_settings_tabs
      base.alias_method :project_settings_tabs, :project_settings_tabs_with_task_weight
    end

    def project_settings_tabs_with_task_weight
      tabs = project_settings_tabs_without_task_weight
      if @project && @project.module_enabled?(:task_weight) &&
         User.current.allowed_to?({ controller: 'project_task_weight_settings', action: 'save' }, @project)
        tabs = tabs + [{
          name: 'task_weight',
          action: :edit_project,
          partial: 'projects/settings/task_weight',
          label: :label_task_weight_settings
        }]
      end
      tabs
    end
  end
end
