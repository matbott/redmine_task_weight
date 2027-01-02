class TaskWeightsController < ApplicationController
  menu_item :task_weight_report
  before_action :find_project_by_project_id, only: [:index]

  def index
    authorize :task_weights, :index, false
    return if response.status == 403 || performed?

    @period = params[:period].presence || 'this_month'
    @period_date_range = case @period
                         when 'last_30_days'
                           30.days.ago.beginning_of_day..Time.current
                         when 'this_year'
                           Date.today.beginning_of_year.beginning_of_day..Date.today.end_of_year.end_of_day
                         when 'all_time'
                           nil
                         else # 'this_month'
                           Date.today.beginning_of_month.beginning_of_day..Date.today.end_of_month.end_of_day
                         end

    weight_field = RedmineTaskWeight::Configuration.weight_field

    @user_stats = {} # { user_name => { open_count: 0, open_weight: 0.0, closed_count: 0, closed_weight: 0.0 } }

    # 1. Open issues (current pending workload).
    open_statuses = IssueStatus.where(is_closed: false).pluck(:id)
    open_issues = @project.issues.where(status_id: open_statuses)

    load_weights(open_issues, weight_field).each do |issue, weight_val|
      user_name = issue.assigned_to ? issue.assigned_to.name : l(:label_unassigned)

      @user_stats[user_name] ||= { open_count: 0, open_weight: 0.0, closed_count: 0, closed_weight: 0.0 }
      @user_stats[user_name][:open_count] += 1
      @user_stats[user_name][:open_weight] += weight_val
    end

    # 2. Closed issues (score completed during the selected period).
    closed_statuses = IssueStatus.where(is_closed: true).pluck(:id)
    closed_issues = @project.issues.where(status_id: closed_statuses)
    if @period_date_range
      if Issue.column_names.include?('closed_on')
        closed_issues = closed_issues.where(closed_on: @period_date_range)
      else
        closed_issues = closed_issues.where(updated_on: @period_date_range)
      end
    end

    load_weights(closed_issues, weight_field).each do |issue, weight_val|
      user_name = issue.assigned_to ? issue.assigned_to.name : l(:label_unassigned)

      @user_stats[user_name] ||= { open_count: 0, open_weight: 0.0, closed_count: 0, closed_weight: 0.0 }
      @user_stats[user_name][:closed_count] += 1
      @user_stats[user_name][:closed_weight] += weight_val
    end

    # 3. KPI summary metrics.
    @total_open_issues = @user_stats.values.sum { |s| s[:open_count] }
    @total_open_weight = @user_stats.values.sum { |s| s[:open_weight] }.round(1)

    active_users = @user_stats.select { |k, v| k != l(:label_unassigned) && v[:open_count] > 0 }
    @active_user_count = active_users.size
    @avg_open_weight_per_user = @active_user_count > 0 ? (@total_open_weight.to_f / @active_user_count).round(1) : 0.0

    top_user_pair = active_users.max_by { |k, v| v[:open_weight] }
    @top_loaded_user = top_user_pair ? top_user_pair[0] : nil
    @top_loaded_weight = top_user_pair ? top_user_pair[1][:open_weight].round(1) : 0.0

    @total_closed_issues = @user_stats.values.sum { |s| s[:closed_count] }
    @total_closed_weight = @user_stats.values.sum { |s| s[:closed_weight] }.round(1)
  end

  private

  # Yields [issue, weight] for the given scope reading only the weight
  # custom values in one query instead of loading every custom value of
  # every issue.
  def load_weights(scope, weight_field)
    issues = scope.includes(:assigned_to, :custom_values).to_a
    return issues.map { |issue| [issue, 1.0] } unless weight_field

    weight_values = {}
    CustomValue.where(customized_type: 'Issue', customized_id: issues.map(&:id),
                      custom_field_id: weight_field.id).pluck(:customized_id, :value).each do |issue_id, value|
      weight_values[issue_id] = value.to_f
    end

    issues.map do |issue|
      val = weight_values[issue.id]
      [issue, (val && val > 0 ? val : 1.0)]
    end
  end
end
