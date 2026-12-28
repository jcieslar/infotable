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

# create_users has 3 users: 2 match a search for "o"
class LimitedExportTable < Infotable::Base
  query { User.all }
  export_formats :csv, :json
  max_export_rows 2
  column :name, searchable: true
end

class UnlimitedExportTable < Infotable::Base
  query { User.all }
  max_export_rows nil
  column :name
end

class AuditedExportTable < Infotable::Base
  class << self
    attr_accessor :exports
  end

  query { User.all }
  export_formats :csv, :json
  scope :all
  scope :active do |query| query.where(status: "active") end
  on_export { |export| AuditedExportTable.exports << export }
  column :name, sortable: true, searchable: true, filterable: true
  column :age, type: :integer, sortable: true
end

class FailingAuditExportTable < Infotable::Base
  query { User.all }
  on_export { |_export| raise "audit log is down" }
  column :name
end
