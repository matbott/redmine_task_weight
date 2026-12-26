class ProjectTaskWeightSettingsController < ApplicationController
  before_action :find_project_by_project_id, only: [:save]

  def save
    authorize :project_task_weight_settings, :save, false
    return if response.status == 403 || performed?

    settings = (Setting.plugin_redmine_task_weight || {}).deep_dup
    settings['project_rules'] ||= {}

    incoming = params[:project_rules] && params[:project_rules][@project.id.to_s]
    mode = (incoming && incoming[:mode].presence) || params[:mode].presence || 'factorial'
    unless %w[factorial priority manual].include?(mode)
      render_403
      return
    end

    project_settings = (settings['project_rules'][@project.id.to_s] || {}).dup
    project_settings['mode'] = mode
    settings['project_rules'][@project.id.to_s] = project_settings

    Setting.plugin_redmine_task_weight = settings
    flash[:notice] = l(:notice_successful_update)
    redirect_to settings_project_path(@project)
  end
end
