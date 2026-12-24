# The /editing page, inline: double-click a cell, or focus it and press Enter or F2, to edit it in
# place. Enter or leaving the field saves, Escape cancels; selects save when you pick an option.
# The footer totals (aggregate:) follow the edits.
class EditableUsersTable < Infotable::Base
  query { User.all }

  column :id, label: "ID", type: :integer, sortable: true
  column :name, label: "Name", sortable: true, searchable: true, editable: { required: true, input: { maxlength: 80 } }
  column :email, label: "Email", sortable: true, searchable: true, editable: true
  column :company, label: "Company", sortable: true, filterable: true, filter_type: :select,
                   filter_options: -> { User.distinct.pluck(:company).compact.sort }, editable: true
  column :status, label: "Status", type: :badge, sortable: true, formatter: :badge,
                  formatter_options: { colors: { active: "green", inactive: "gray", pending: "yellow" } },
                  editable: { options: %w[active inactive pending] }
  column :age, label: "Age", type: :integer, sortable: true, editable: { input: { min: 0, max: 130 } }, aggregate: :avg
  column :salary, label: "Salary", type: :decimal, sortable: true, formatter: :currency, editable: true, aggregate: :sum, width: "160px"
  column :created_at, label: "Joined", type: :datetime, sortable: true, formatter: :date, formatter_options: { format: :short }

  checkbox_column
  row_link ->(user) { "#user-#{user.id}" } # editable cells do not follow it: a click there is for the editor
  per_page 10
  default_sort :id, :asc
  table_min_height "0px"
  table_max_height "none"
  url_state false
end
