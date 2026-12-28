# Tables of the export tests (formats, limits, the on_export hook)
class ExportFormatsTable < Infotable::Base
  query { User.all }
  export_formats :csv, :xlsx, :json
  default_sort :name
  column :name, label: "Name", sortable: true, searchable: true
  column :company, label: "Company"
  column :age, label: "Age", type: :integer, sortable: true
  column :salary, label: "Salary", type: :decimal, formatter: :currency
  column :active, label: "Active", type: :boolean, value: ->(user) { user.status == "active" }
  column :labels, label: "Labels", value: ->(user) { [ user.status, user.company ].compact }
  column :created_at, label: "Joined", type: :datetime
  column :actions, type: :action, formatter: :action, formatter_options: { actions: [ { label: "View", url: ->(user) { "#user-#{user.id}" } } ] }
end

class JsonFirstExportTable < Infotable::Base
  query { User.all }
  export_formats :json, :csv
  column :name
end
