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

# live_updates: archived users are outside the query, "Locked Inc" users fail authorize_edit
class LiveRowsTable < Infotable::Base
  query { User.where.not(status: "archived") }
  live_updates
  authorize_edit { |_controller, user| user.company != "Locked Inc" }
  column :name, editable: true
  column :company
end

# One stream per account (the block), and only for pages the table's authorize lets in
class AccountLiveTable < Infotable::Base
  query { User.all }
  authorize { |controller| controller.params[:let_me_in] != "0" }
  live_updates { |controller| controller.params[:account].presence }
  column :name
end

# The row features on an association column, next to batch checkboxes whose action applies per row
class AuthoredRowsTable < Infotable::Base
  query { Post.where.not(status: "hidden") }
  default_sort :title
  live_updates
  row_detail { |post| "/posts/#{post.id}" }
  batch_actions do
    action :publish, if: ->(post) { post.status == "draft" }, handler: ->(posts) { posts.update_all(status: "published") }
  end
  column :title
  column :author, association: true, partial: "users/status_cell"
end
