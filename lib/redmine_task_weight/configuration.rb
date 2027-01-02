module RedmineTaskWeight
  # Single source of truth for the plugin settings, the weight custom field
  # lookup and the automatic recalculation of already existing issues.
  module Configuration
    WEIGHT_FIELD_NAMES = ['Peso de la Tarea', 'Task Weight', 'Peso', 'Weight'].freeze
    MODES = %w[factorial priority manual].freeze

    module_function

    # Raw plugin settings hash. Always returns a hash (the plugin may be
    # installed but never configured).
    def settings
      Setting.plugin_redmine_task_weight || {}
    end

    def rules
      (settings['project_rules'] || {}).with_indifferent_access
    end

    def project_rule(project_id)
      return {}.with_indifferent_access if project_id.blank?

      rules[project_id.to_s] || {}.with_indifferent_access
    end

    def mode(project_id)
      project_rule(project_id)[:mode].presence || 'factorial'
    end

    def weight_field
      target_id = settings['weight_custom_field_id']
      if target_id.present?
        field = IssueCustomField.find_by(id: target_id.to_i)
        return field if field
      end

      WEIGHT_FIELD_NAMES.each do |name|
        field = IssueCustomField.find_by(name: name)
        return field if field
      end

      nil
    end

    # Returns the weight custom field only when it actually applies to the
    # issue (project + tracker). Writes to custom_field_values are ignored
    # for fields that are not available to the issue, which is the root cause
    # of the "weight is never stored" bug on trackers that do not carry the
    # field.
    def available_weight_field_for(issue)
      field = weight_field
      return nil unless field

      issue.available_custom_fields.include?(field) ? field : nil
    end

    # Automatic weight for one issue, using the plugin rules of its project.
    def weight_for_issue(issue)
      rule = project_rule(issue.project_id)
      mode = rule[:mode].presence || 'factorial'
      return nil if mode == 'manual'

      compute(mode: mode,
              rule: rule,
              tracker_id: issue.tracker_id,
              category_id: issue.category_id,
              priority_id: issue.priority_id,
              priority: issue.priority,
              custom_field_id: nil,
              extra_value: nil)
    end

    # Pure calculation shared by the Issue patch, the recalculation job and
    # the (optional) tests. It mirrors the JavaScript preview of the issue
    # form: multiplicative formula in factorial mode, configured factor or
    # priority position in priority mode.
    def compute(mode:, rule:, tracker_id:, category_id:, priority_id:, priority: nil,
                custom_field_id: nil, extra_value: nil)
      rule = (rule || {}).with_indifferent_access

      if mode == 'priority'
        prio_factors = (rule[:priority_factors] || {}).with_indifferent_access
        if priority_id.present? && prio_factors[priority_id.to_s].present?
          return prio_factors[priority_id.to_s].to_f
        end

        return priority.position.to_f if priority

        return 1.0
      end

      # Mode factorial
      tracker_factors = (rule[:tracker_factors] || {}).with_indifferent_access
      tracker_f = (tracker_id.present? && tracker_factors[tracker_id.to_s].present?) ? tracker_factors[tracker_id.to_s].to_f : 1.0

      cat_factors = (rule[:category_factors] || {}).with_indifferent_access
      c_id = category_id.present? ? category_id.to_s : '0'
      cat_f = (cat_factors[c_id] || 1.0).to_f

      prio_factors = (rule[:priority_factors] || {}).with_indifferent_access
      prio_f = if priority_id.present? && prio_factors[priority_id.to_s].present?
                 prio_factors[priority_id.to_s].to_f
               elsif priority
                 priority.position.to_f
               else
                 1.0
               end

      custom_cf_f = 1.0
      cf_id = custom_field_id.presence
      if cf_id
        val = extra_value.to_s.strip
        if val.present?
          cf_factors_all = (rule[:custom_field_factors] || {}).with_indifferent_access
          cf_factors = (cf_factors_all[cf_id] || {}).with_indifferent_access

          if cf_factors[val].present?
            custom_cf_f = cf_factors[val].to_f
          elsif val.match?(/\A-?\d+(\.\d+)?\z/) && val.to_f > 0
            custom_cf_f = val.to_f
          end
        end
      end

      (tracker_f * cat_f * prio_f * custom_cf_f).round(2)
    end

    def format_weight(val)
      f = val.to_f
      (f % 1 == 0) ? f.to_i.to_s : f.round(2).to_s
    end
  end
end
