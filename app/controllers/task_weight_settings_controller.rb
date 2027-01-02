class TaskWeightSettingsController < ApplicationController
  before_action :require_admin
  before_action :find_weight_field, only: [:field_visibility]

  # Show the visibility form (the plugin settings page includes it, this
  # action exists for the form's target as a GET fallback).
  def index
    redirect_to plugin_settings_path(Redmine::Plugin.find(:redmine_task_weight))
  end

  # Update which non-administrator roles see the weight custom field in the
  # issue form. Administrators always see it.
  #
  # Redmine 7 hides a field from regular users when `visible` is false: the
  # field's `visible_by?` is `visible? || roles.intersect?(user_roles)` (plus
  # the admin bypass), so a field with visible=true is visible to everybody
  # regardless of the role list. That is why this action forces visible=false
  # and stores the selected roles; at least one role is required by
  # CustomField#validate_custom_field when visible is false.
  def field_visibility
    role_ids = Array(params[:task_weight_role_ids]).map(&:to_i).select { |id| id > 0 }
    role_ids &= Role.givable.pluck(:id)

    @weight_field.roles = Role.where(id: role_ids).to_a
    @weight_field.visible = false
    if @weight_field.save
      flash[:notice] = l(:label_task_weight_visibility_updated)
    else
      flash[:error] = @weight_field.errors.full_messages.join('; ').presence ||
                      l(:label_task_weight_visibility_invalid)
    end
    redirect_to plugin_settings_path(Redmine::Plugin.find(:redmine_task_weight))
  end

  private

  def find_weight_field
    @weight_field = RedmineTaskWeight::Configuration.weight_field
    render_404 unless @weight_field
  end
end
