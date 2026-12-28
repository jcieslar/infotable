module Infotable
  # The quick picks of a date filter, sent as its operator (`filters[created_at][op]=last_7_days`).
  # Each one is a range of whole days counted back from today in Time.zone when the request runs,
  # so a saved or shared link keeps meaning "the last 7 days".
  module DatePresets
    RANGES = {
      "today" => ->(today) { today..today },
      "yesterday" => ->(today) { today.yesterday..today.yesterday },
      "last_7_days" => ->(today) { (today - 6)..today },
      "last_30_days" => ->(today) { (today - 29)..today },
      "this_month" => ->(today) { today.all_month },
      "last_month" => ->(today) { today.prev_month.all_month },
      "this_year" => ->(today) { today.all_year }
    }.freeze

    module_function

    def names
      RANGES.keys
    end

    # The days a preset covers (a Range of Dates), nil when there is no such preset
    def range(name, today = Date.current)
      RANGES[name.to_s]&.call(today)
    end
  end
end
