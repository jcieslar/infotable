# The /rows page: a cell from the app's partial (status), expandable rows (the chevron, or Right and
# Left on a focused row, opens /users/:id/details below the row) and live updates (rows change when
# the app calls Infotable.broadcast_row_update and friends).
class DetailedUsersTable < Infotable::Base
  query { User.all }

  column :name, label: "Name", sortable: true, searchable: true, editable: { required: true }
  column :email, label: "Email", sortable: true, searchable: true
  column :status, label: "Status", partial: "users/status_pill", filterable: true, filter_type: :select,
                  filter_options: %w[active inactive pending]
  column :age, label: "Age", type: :integer, sortable: true
  column :company, label: "Company", visible: false

  row_detail { |user| main_app.details_user_path(user) }
  live_updates
  batch_actions do
    action :activate, if: ->(user) { user.status != "active" }, handler: ->(users) { users.update_all(status: "active") && "Activated" }
  end
  row_link ->(user) { "#user-#{user.id}" } # the chevron does not follow it
  per_page 10
  default_sort :name
  table_min_height "0px"
  table_max_height "none"
  url_state false
end
