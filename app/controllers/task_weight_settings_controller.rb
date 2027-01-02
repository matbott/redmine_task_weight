class TaskWeightSettingsController < ApplicationController
  before_action :require_admin
  before_action :find_weight_field, only: [:field_visibility]

  # Show the visibility form (the plugin settings page includes it, this
  # action exists for the form's target as a GET fallback).
  def index
    redirect_to plugin_settings_path(Redmine::Plugin.find(:redmine_task_weight))
  end

  # Update which non-administrator roles see the weight custom field in the
  # issue form. Administrators always see it; regular users never do unless
  # their role is checked here.
  def field_visibility
    role_ids = Array(params[:task_weight_role_ids]).map(&:to_i).select { |id| id > 0 }
    role_ids &= Role.givable.pluck(:id)

    @weight_field.roles = Role.where(id: role_ids).to_a
    flash[:notice] = l(:label_task_weight_visibility_updated)
    redirect_to plugin_settings_path(Redmine::Plugin.find(:redmine_task_weight))
  end

  private

  def find_weight_field
    @weight_field = RedmineTaskWeight::Configuration.weight_field
    render_404 unless @weight_field
  end
end
