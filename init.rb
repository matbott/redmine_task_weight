require File.expand_path('../lib/redmine_task_weight/hooks', __FILE__)
require File.expand_path('../lib/redmine_task_weight/configuration', __FILE__)
require File.expand_path('../lib/redmine_task_weight/manual_override', __FILE__)
require File.expand_path('../lib/redmine_task_weight/recalculator', __FILE__)
require File.expand_path('../lib/redmine_task_weight/issue_patch', __FILE__)
require File.expand_path('../lib/redmine_task_weight/project_patch', __FILE__)
require File.expand_path('../lib/redmine_task_weight/projects_helper_patch', __FILE__)

# Apply the patches for automatic weight calculation and module activation.
def apply_task_weight_patches
  unless Issue.included_modules.include?(RedmineTaskWeight::IssuePatch)
    Issue.include(RedmineTaskWeight::IssuePatch)
  end
  unless Project.included_modules.include?(RedmineTaskWeight::ProjectPatch)
    Project.include(RedmineTaskWeight::ProjectPatch)
    Project.prepend(RedmineTaskWeight::ProjectModulesPatch)
  end
  helper = ProjectsHelper
  unless helper.included_modules.include?(RedmineTaskWeight::ProjectsHelperPatch)
    helper.include(RedmineTaskWeight::ProjectsHelperPatch)
  end
end

apply_task_weight_patches

if defined?(ActiveSupport::Reloader)
  ActiveSupport::Reloader.to_prepare do
    apply_task_weight_patches
  end
elsif Rails.configuration.respond_to?(:to_prepare)
  Rails.configuration.to_prepare do
    apply_task_weight_patches
  end
end

Redmine::Plugin.register :redmine_task_weight do
  name 'Redmine Task Weight Plugin'
  author 'matbott & 🤖'
  author_url 'https://github.com/matbott/redmine_task_weight'
  url 'https://github.com/matbott/redmine_task_weight'
  description 'Automatically calculate issue workload weights using configurable per-project factors.'
  version '1.4.1'

  # Global plugin settings under Administration -> Plugins -> Configure.
  settings default: { 'project_rules' => {} }, partial: 'settings/redmine_task_weight_settings'

  # Project module that enables the workload report for each project.
  project_module :task_weight do
    permission :view_task_weight_report, { task_weights: [:index] }, read: true
    permission :manage_task_weight_rules,
               { project_task_weight_settings: [:save, :recalculate] },
               require: :member,
               read: false
  end

  # Project report menu entry.
  menu :project_menu,
       :task_weight_report,
       { controller: 'task_weights', action: 'index' },
       caption: :label_task_weight_report,
       param: :project_id,
       permission: :view_task_weight_report,
       after: :issues
end


# Create the weight custom field when Redmine starts, if needed.
# The field is visible by definition so administrators can see and adjust
# it; the plugin settings partial restricts it to the administrator roles
# (see _redmine_task_weight_settings.html.erb), so regular users do not see
# it in the issue form and cannot change their own statistics.
Rails.configuration.after_initialize do
  begin
    if CustomField.table_exists? &&
       !IssueCustomField.exists?(name: RedmineTaskWeight::Configuration::WEIGHT_FIELD_NAMES)
      field_name = 'Task Weight'
      IssueCustomField.create!(
        name: field_name,
        field_format: 'float',
        is_required: false,
        is_for_all: false,
        is_filter: true,
        visible: false, # Hidden from regular users; roles are selected in the plugin settings.
        default_value: '1',
        description: 'Managed automatically by redmine_task_weight'
      )
      Rails.logger.info "[redmine_task_weight] Custom field '#{field_name}' created automatically."
    end
  rescue => e
    Rails.logger.error "[redmine_task_weight] Error while checking the custom field: #{e.message}"
  end
end
