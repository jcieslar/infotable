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
