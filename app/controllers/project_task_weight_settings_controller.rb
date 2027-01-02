class ProjectTaskWeightSettingsController < ApplicationController
  before_action :find_project_by_project_id, only: [:save, :recalculate]

  # Save the calculation mode of the project. The factor tables are managed
  # from Administration -> Plugins -> Configure; this action only touches the
  # mode and keeps the rest of the project settings (and the other projects)
  # untouched.
  def save
    authorize :project_task_weight_settings, :save, false
    return if response.status == 403 || performed?

    settings = (Setting.plugin_redmine_task_weight || {}).deep_dup
    settings['project_rules'] ||= {}

    incoming = params[:project_rules] && params[:project_rules][@project.id.to_s]
    mode = (incoming && incoming[:mode].presence) || params[:mode].presence || 'factorial'
    unless RedmineTaskWeight::Configuration::MODES.include?(mode)
      render_403
      return
    end

    project_settings = (settings['project_rules'][@project.id.to_s] || {}).dup
    project_settings['mode'] = mode
    settings['project_rules'][@project.id.to_s] = project_settings

    Setting.plugin_redmine_task_weight = settings
    flash[:notice] = l(:notice_successful_update)
    redirect_to settings_project_path(@project, tab: 'task_weight')
  end

  # Apply the current rules of the project to the issues that already exist.
  # Manual overrides are preserved. include_closed=1 also recalculates the
  # closed issues (the completed score).
  #
  # It is a regular POST (with the CSRF token) so it cannot be triggered from
  # an <img>/<link> tag on a third party page, and it requires the module.
  def recalculate
    authorize :project_task_weight_settings, :recalculate, false
    return if response.status == 403 || performed?

    unless @project.module_enabled?(:task_weight)
      render_404
      return
    end

    include_closed = params[:include_closed].to_s == '1'
    result = RedmineTaskWeight::Recalculator.recalculate_project(@project, include_closed: include_closed)

    flash[:notice] = t(:label_task_weight_recalculated,
                       updated: result[:updated],
                       manual: result[:skipped_manual],
                       unavailable: result[:skipped_unavailable])
    redirect_to settings_project_path(@project, tab: 'task_weight')
  end
end
