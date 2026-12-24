# The /themes page: one table definition in the three built-in themes. This one uses
# config.theme (:default); CompactUsersTable and ComfortableUsersTable inherit it and switch theme.
class ThemedUsersTable < Infotable::Base
  query { User.all }

  column :id, label: "ID", type: :integer, sortable: true, pinned: :left
  column :name, label: "Name", sortable: true, searchable: true, filterable: true, filter_type: :text,
                formatter: ->(value, record) { tag.strong(value) }
  column :email, label: "Email", sortable: true, searchable: true
  column :company, label: "Company", sortable: true, filterable: true, filter_type: :select,
                   filter_options: -> { User.distinct.pluck(:company).compact.sort }
  column :status, label: "Status", type: :badge, sortable: true, formatter: :badge,
                  formatter_options: { colors: { active: "green", inactive: "gray", pending: "yellow" } }
  column :age, label: "Age", type: :integer, sortable: true
  column :salary, label: "Salary", type: :decimal, sortable: true, formatter: :currency
  column :created_at, label: "Joined", type: :datetime, sortable: true, formatter: :date, formatter_options: { format: :short }

  checkbox_column
  per_page 6
  per_page_options [ 6, 12, 25 ]
  default_sort :name, :asc
  table_min_height "0px"
  table_max_height "none"
  url_state false
end
