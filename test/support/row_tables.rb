# Tables of the row features: cell partials, expandable rows, live updates

# A cell from the app's partial (test/dummy/app/views/users/_status_cell.html.erb)
class PartialCellsTable < Infotable::Base
  query { User.all }
  per_page 2
  default_sort :name
  infinite_scroll true
  column :name, sortable: true, editable: true
  column :status, partial: "users/status_cell"
  column :age, type: :integer, partial: "users/status_cell", aggregate: :sum
end

# row_detail: the URL comes from the app's routes (main_app); pending users have no detail
class DetailRowsTable < Infotable::Base
  query { User.all }
  default_sort :name
  checkbox_column
  row_detail { |user| main_app.details_user_path(user) unless user.status == "pending" }
  column :name, sortable: true
  column :salary, type: :decimal, aggregate: :sum
end

class InheritedDetailRowsTable < DetailRowsTable
end
