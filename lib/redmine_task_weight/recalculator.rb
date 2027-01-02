module RedmineTaskWeight
  module Recalculator
    module_function

    # Recalculate the stored weight of the existing issues of a project.
    # Used when the plugin module is enabled on a project that already has
    # issues and from the "apply to existing issues" action of the settings.
    #
    # Returns a result hash: { updated:, skipped_manual:, skipped_unavailable: }
    #
    # * only open issues by default (the pending workload), all issues when
    #   +include_closed+ is true;
    # * a value that is neither the automatic result nor the Redmine default
    #   is a manual override and is kept untouched (see ManualOverride);
    # * in manual mode nothing is recalculated.
    def recalculate_project(project, include_closed: false, dry_run: false)
      result = { updated: 0, skipped_manual: 0, skipped_unavailable: 0 }
      field = Configuration.weight_field
      return result unless field
      return result unless project.module_enabled?(:task_weight)
      return result if Configuration.mode(project.id) == 'manual'

      rule = Configuration.project_rule(project.id)
      mode = rule[:mode].presence || 'factorial'

      scope = project.issues.includes(:custom_values, :priority)
      unless include_closed
        scope = scope.where(status_id: IssueStatus.where(is_closed: false).pluck(:id))
      end

      scope.find_each do |issue|
        # The field must be available for the issue (project + tracker):
        # otherwise Redmine discards the value on save.
        unless issue.available_custom_fields.include?(field)
          result[:skipped_unavailable] += 1
          next
        end

        auto = automatic_weight(issue, rule, mode)
        next if auto.nil?

        formatted = Configuration.format_weight(auto)
        current = current_weight(issue, field)

        if current.present? && current != formatted && ManualOverride.manual?(current, auto, field)
          result[:skipped_manual] += 1
          next
        end

        next if current == formatted

        set_weight(issue, field, formatted) unless dry_run
        result[:updated] += 1
      end

      result
    end

    # Recalculate one issue; same rules as recalculate_project.
    def recalculate_issue(issue)
      project = issue.project
      return false unless project && project.module_enabled?(:task_weight)
      return false if Configuration.mode(project.id) == 'manual'

      field = Configuration.weight_field
      return false unless field
      return false unless issue.available_custom_fields.include?(field)

      rule = Configuration.project_rule(project.id)
      mode = rule[:mode].presence || 'factorial'
      auto = automatic_weight(issue, rule, mode)
      return false if auto.nil?

      formatted = Configuration.format_weight(auto)
      current = current_weight(issue, field)
      return false if current == formatted
      return false if current.present? && ManualOverride.manual?(current, auto, field)

      set_weight(issue, field, formatted)
      true
    end

    def automatic_weight(issue, rule, mode)
      rule = (rule || {}).with_indifferent_access
      Configuration.compute(
        mode: mode,
        rule: rule,
        tracker_id: issue.tracker_id,
        category_id: issue.category_id,
        priority_id: issue.priority_id,
        priority: issue.priority,
        custom_field_id: rule[:custom_field_id].presence,
        extra_value: extra_value(issue, rule[:custom_field_id])
      )
    end

    def extra_value(issue, custom_field_id)
      return nil if custom_field_id.blank?

      cv = issue.custom_values.detect { |v| v.custom_field_id == custom_field_id.to_i }
      cv&.value
    end

    def current_weight(issue, field)
      cv = issue.custom_values.detect { |v| v.custom_field_id == field.id }
      cv&.value.to_s.strip
    end

    def set_weight(issue, field, formatted)
      cv = issue.custom_values.detect { |v| v.custom_field_id == field.id }
      if cv
        cv.update_columns(value: formatted)
      else
        CustomValue.create!(customized_type: 'Issue', customized_id: issue.id,
                            custom_field_id: field.id, value: formatted)
      end
      issue.update_columns(updated_on: Time.now)
    rescue StandardError => e
      Rails.logger.error "[redmine_task_weight] Could not update issue ##{issue.id}: #{e.message}"
    end
  end
end
