module RedmineTaskWeight
  # Enabling the :task_weight module on a project that already has issues
  # should set the weight of those issues (it is the usual case: the module
  # is enabled after the project exists). Redmine stores the enabled modules
  # in an association, so there is no saved_changes on the project itself:
  # the hook is armed in the assignment and the recalculation runs once,
  # after the change is committed.
  module ProjectPatch
    extend ActiveSupport::Concern

    included do
      after_commit :redmine_task_weight_recalculate_after_enable, on: [:create, :update]
    end

    # Called by the enabled_module_names= override below.
    def arm_task_weight_recalculation!
      @task_weight_recalculate_on_commit = true
    end

    def task_weight_recalculation_armed?
      @task_weight_recalculate_on_commit == true
    end

    private

    def redmine_task_weight_recalculate_after_enable
      return unless @task_weight_recalculate_on_commit
      @task_weight_recalculate_on_commit = false

      return unless module_enabled?(:task_weight)
      return unless Configuration.weight_field

      result = Recalculator.recalculate_project(self, include_closed: false)
      Rails.logger.info "[redmine_task_weight] Recalculated project ##{id}: #{result[:updated]} updated, " \
                        "#{result[:skipped_manual]} manual overrides kept, " \
                        "#{result[:skipped_unavailable]} issues without the weight field"
    end
  end

  module ProjectModulesPatch
    def enabled_module_names=(value)
      had = module_enabled?(:task_weight)
      super
      now = enabled_module_names.include?('task_weight')
      arm_task_weight_recalculation! if !had && now
      value
    end
  end
end
