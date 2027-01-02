module RedmineTaskWeight
  # Tells apart a weight stored automatically by the plugin from one typed by
  # a person.
  #
  # A stored value cannot be classified from the number alone: the Redmine
  # default ('1') is just another string, and so is a stale value left by an
  # earlier calculation. What decides it is whether a non-administrator could
  # ever have typed it:
  #
  # * the weight field is hidden from regular users (administration roles are
  #   the only ones who see the issue form field);
  # * therefore a value equal to the Redmine default is never a manual entry
  #   (Redmine writes the default itself on issue creation);
  # * only a non-default value that differs from the automatic result is a
  #   manual override and must be preserved.
  module ManualOverride
    module_function

    def default_value?(current, field)
      v = current.to_s.strip
      return true if v.empty?

      default = field.default_value.to_s.strip
      return v == '1' if default.empty?

      v == default
    end

    # True when the stored value looks like a real manual entry: present,
    # not the Redmine default, and different from the automatic result.
    def manual?(current, auto, field)
      return false if default_value?(current, field)

      current.present? && (current.to_f - auto.to_f).abs > 0.01
    end
  end
end
