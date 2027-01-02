module RedmineTaskWeight
  module IssuePatch
    extend ActiveSupport::Concern

    included do
      before_save :calculate_and_assign_weight
    end

    private

    def calculate_and_assign_weight
      return unless self.project && self.project.module_enabled?(:task_weight)

      weight_field = Configuration.weight_field
      unless weight_field
        Rails.logger.warn '[redmine_task_weight] Task Weight custom field was not found.'
        return
      end

      # Writing to a custom field that is not available for this issue
      # (wrong project/tracker) is silently discarded by Redmine, so bail
      # out early instead of pretending the value was stored.
      unless available_custom_fields.include?(weight_field)
        Rails.logger.warn "[redmine_task_weight] Issue ##{self.id || 'new'}: weight field " \
                          "##{weight_field.id} is not available for tracker ##{tracker_id}; skipping."
        return
      end

      mode = Configuration.mode(self.project_id)

      # Manual mode never calculates or overwrites a weight.
      if mode == 'manual'
        Rails.logger.info "[redmine_task_weight] Issue ##{self.id || 'new'}: project is in manual mode; skipping automatic calculation."
        return
      end

      rule = Configuration.project_rule(self.project_id)
      auto_weight = compute_weight_for_current_attributes(rule, mode)

      # 1. Read the previously stored value, if the issue already exists.
      saved_cv = self.custom_values.find { |v| v.custom_field_id == weight_field.id }
      saved_val_str = (saved_cv&.respond_to?(:value_was) && saved_cv.value_was.present? ? saved_cv.value_was : saved_cv&.value).to_s.strip

      # 2. Read the value submitted in the current request.
      submitted_val_str = self.custom_field_value(weight_field.id).to_s.strip

      # 3. An explicit manual override submitted by an authorized user wins.
      #    On an existing issue, only when the factors did not change; when
      #    they did, the submitted value is respected unless it is exactly
      #    the value the old factors would have produced.
      if self.persisted?
        tracker_changed  = self.respond_to?(:tracker_id_changed?)  && self.tracker_id_changed?
        category_changed = self.respond_to?(:category_id_changed?) && self.category_id_changed?
        priority_changed = self.respond_to?(:priority_id_changed?) && self.priority_id_changed?

        extra_cf_changed = false
        extra_cf_id = rule[:custom_field_id]
        if extra_cf_id.present?
          extra_cv = self.custom_values.find { |v| v.custom_field_id == extra_cf_id.to_i }
          extra_cf_changed = extra_cv&.respond_to?(:value_changed?) && extra_cv.value_changed?
        end

        factors_changed = tracker_changed || category_changed || priority_changed || extra_cf_changed

        if !factors_changed
          # A manual weight typed in the form (differs from the stored one)
          # is preserved; other saves keep the stored value untouched.
          if submitted_val_str.present? && submitted_val_str != saved_val_str
            Rails.logger.info "[redmine_task_weight] Issue ##{self.id}: weight manually updated to '#{submitted_val_str}'."
            return
          end

          if saved_val_str.present?
            Rails.logger.info "[redmine_task_weight] Issue ##{self.id}: factors unchanged; keeping existing weight '#{saved_val_str}'."
            return
          end
        else
          # Factors changed: if the stored value is not the old automatic
          # value it is a manual override and survives the recalculation.
          if saved_val_str.present? && saved_val_str.to_f > 0
            old_tracker_id  = (self.respond_to?(:tracker_id_was) ? self.tracker_id_was : tracker_id)
            old_category_id = (self.respond_to?(:category_id_was) ? self.category_id_was : category_id)
            old_priority_id = (self.respond_to?(:priority_id_was) ? self.priority_id_was : priority_id)

            old_auto_weight = Configuration.compute(
              mode: mode,
              rule: rule,
              tracker_id: old_tracker_id,
              category_id: old_category_id,
              priority_id: old_priority_id,
              priority: priority_for(old_priority_id),
              custom_field_id: rule[:custom_field_id].presence,
              extra_value: extra_value_of(rule[:custom_field_id])
            )
            if (saved_val_str.to_f - old_auto_weight).abs > 0.01
              Rails.logger.info "[redmine_task_weight] Issue ##{self.id}: keeping manual override '#{saved_val_str}' after factor changes."
              return
            end
          end

          # The user typed a value for the new factors: respect it.
          if submitted_val_str.present? && submitted_val_str != saved_val_str &&
             (submitted_val_str.to_f - auto_weight).abs > 0.01
            Rails.logger.info "[redmine_task_weight] Issue ##{self.id}: factors changed, manual weight '#{submitted_val_str}' submitted."
            return
          end
        end
      else
        # New issue with an explicit non-automatic weight.
        if submitted_val_str.present?
          submitted_val_f = submitted_val_str.to_f
          if (submitted_val_f - auto_weight).abs > 0.01 && submitted_val_f > 0
            Rails.logger.info "[redmine_task_weight] New issue: preserving submitted manual weight '#{submitted_val_f}'."
            return
          end
        end
      end

      assign_weight_value(weight_field, auto_weight)
    end

    def compute_weight_for_current_attributes(rule, mode)
      Configuration.compute(
        mode: mode,
        rule: rule,
        tracker_id: tracker_id,
        category_id: category_id,
        priority_id: priority_id,
        priority: priority,
        custom_field_id: rule[:custom_field_id].presence,
        extra_value: extra_value_of(rule[:custom_field_id])
      )
    end

    def extra_value_of(custom_field_id)
      return nil if custom_field_id.blank?

      cv = self.custom_values.find { |v| v.custom_field_id == custom_field_id.to_i }
      cv&.value
    end

    def priority_for(priority_id)
      return priority if priority_id == self.priority_id

      IssuePriority.find_by(id: priority_id)
    end

    def assign_weight_value(weight_field, weight_val)
      formatted_str = Configuration.format_weight(weight_val)
      Rails.logger.info "[redmine_task_weight] Assigning automatic weight to issue ##{self.id || 'new'}: #{formatted_str}"
      cv = self.custom_values.find { |v| v.custom_field_id == weight_field.id } ||
           self.custom_values.build(customized: self, custom_field: weight_field)
      cv.value = formatted_str
      self.custom_field_values = { weight_field.id.to_s => formatted_str }
    end
  end
end
