# Scope tabs with row counts and footer totals over every user: each page load runs a COUNT per
# tab and the totals query next to the page's own queries (script/benchmark.rb times it)
class UsersOverviewTable < Infotable::Base
  query { User.all }
  per_page 100

  scope :all, label: "All users"
  scope :active do |query| query.where(status: "active") end
  scope :inactive do |query| query.where(status: "inactive") end
  scope :pending do |query| query.where(status: "pending") end

  column :id, label: "ID", type: :integer, sortable: true
  column :name, sortable: true, searchable: true
  column :status, filterable: true, filter_type: :select, filter_options: %w[active inactive pending]
  column :age, type: :integer, sortable: true, aggregate: :avg
  column :salary, type: :decimal, sortable: true, formatter: :currency, aggregate: :sum
end
