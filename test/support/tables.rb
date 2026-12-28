# Fixtures for table-name resolution tests
class OrderItemsTable < Infotable::Base
  query { Post.all }
  column :title
end

class NotATable
end

class ForbiddenTable < Infotable::Base
  query { User.all }
  authorize { |controller| controller.params[:let_me_in] == "1" }
  column :name
end

class OddPerPageTable < Infotable::Base
  query { User.all }
  per_page 15
  per_page_options [ 10, 25 ]
  column :name
end

class LinkedRowsTable < Infotable::Base
  query { User.all }
  row_link ->(user) { "/users/#{user.id}?a=1&b='2'" }
  column :name
end

class PinnedTable < Infotable::Base
  query { User.all }
  column :id, pinned: :left, sortable: true
  column :name
  column :email, pinned: :right
end

class AssocPostsTable < Infotable::Base
  query { Post.joins(:author) }
  column :title
  column :author, sql: "authors.name", sortable: true, filterable: true, value: ->(post) { post.author.name }
end

class ShoutFormatter < Infotable::Formatters::BaseFormatter
  def format(value, record, options = {})
    "#{value.to_s.upcase}!"
  end
end

# Aggregate table: GROUP BY + virtual (HAVING) column
class AuthorStatsTable < Infotable::Base
  query { Author.left_joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n") }
  per_page 2
  column :name, sortable: true
  column :posts_n, type: :integer, sortable: true, filterable: true, virtual: true, virtual_sql: "COUNT(posts.id)"
end

class RankedAuthorStatsTable < AuthorStatsTable
  query { Author.left_joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n").order("posts_n DESC") }
end

class CountlessTable < Infotable::Base
  query { User.all }
  countless
  per_page 5
  column :name, sortable: true
end

class PreloadedPostsTable < Infotable::Base
  query { Post.all }
  column :title
  column :author, includes: :author, value: ->(post) { post.author.name }
  column :commenters, includes: { comments: :author }, value: ->(post) { post.comments.map { _1.author.name }.join(",") }
end

class NPlusOnePostsTable < Infotable::Base
  query { Post.all }
  column :title
  column :author, value: ->(post) { post.author.name }
end

class SqlSourceTable < Infotable::Base
  query_sql "SELECT u.*, u.age * 2 AS double_age FROM users u WHERE u.status <> 'pending'", model: User
  per_page 2
  column :name, sortable: true, filterable: true, searchable: true
  column :double_age, type: :integer, sortable: true, filterable: true, sql: "users.double_age"
end

# Editing: archived users are outside the query (404), users of "Locked Inc" fail authorize_edit (403)
class EditUsersTable < Infotable::Base
  query { User.where.not(status: "archived") }
  edit_mode :both
  authorize_edit { |_controller, user| user.company != "Locked Inc" }
  column :name, sortable: true, editable: { required: true }
  column :email, editable: true
  column :status, editable: { options: %w[active inactive pending archived] }
  column :age, type: :integer, editable: true
  column :company
end

# Select options from a Proc run in the view context (params here), for the form and for the check of a save
class ProcSelectEditTable < Infotable::Base
  query { User.all }
  edit_mode :both
  column :company, editable: { options: -> { [ [ "Acme Corp", "Acme" ], params[:extra_company] ].compact } }
  column :status, editable: { options: %w[active inactive], required: true }
end

# The query's own LIMIT and OFFSET bound which rows can be edited
class OldestEditTable < Infotable::Base
  query { User.where.not(age: nil).order(age: :desc).limit(1) }
  column :age, type: :integer, editable: true
end

class AllButFirstEditTable < Infotable::Base
  query { User.order(:id).offset(1) }
  column :name, editable: true
end

class TopAuthorEditTable < Infotable::Base
  query { Author.left_joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n").order("posts_n DESC").limit(1) }
  column :name, editable: true
  column :posts_n, type: :integer, virtual: true, virtual_sql: "COUNT(posts.id)"
end

class OldestSqlEditTable < Infotable::Base
  query_sql "SELECT u.* FROM users u WHERE u.age IS NOT NULL ORDER BY u.age DESC LIMIT 1", model: User
  column :age, type: :integer, editable: true
end

class GuardedEditTable < Infotable::Base
  query { User.all }
  authorize { |controller| controller.params[:let_me_in] == "1" }
  column :name, editable: true
end

class ModalOnlyEditTable < Infotable::Base
  query { User.all }
  edit_mode :modal
  column :name, editable: true
end

# on_update gets the permitted attributes and the controller; false without errors still fails the save
class CustomSaveTable < Infotable::Base
  query { User.all }
  on_update do |user, attributes, controller|
    next false if attributes["name"] == "nope"

    user.update(name: attributes["name"].upcase, company: controller.params[:company_from_request])
  end
  column :name, editable: true
  column :company
end

class SqlEditTable < Infotable::Base
  query_sql "SELECT u.*, u.age * 2 AS double_age FROM users u", model: User
  column :name
  column :age, type: :integer, editable: true
  column :double_age, type: :integer
end

# Footer totals over every page: 3 users of create_users, 2 per page
class TotalsTable < Infotable::Base
  query { User.all }
  per_page 2
  default_sort :name
  checkbox_column
  column :name, sortable: true, searchable: true
  column :status, filterable: true, filter_type: :select, filter_options: %w[active inactive pending]
  column :salary, type: :decimal, formatter: :currency, aggregate: :sum
  column :age, type: :integer, aggregate: :avg
  column :email, aggregate: :count
  column :score, type: :decimal, formatter: ->(value, _record) { "~#{value}" }, aggregate: :max
end

class GuardedTotalsTable < Infotable::Base
  query { User.all }
  authorize { |controller| controller.params[:let_me_in] == "1" }
  column :salary, type: :decimal, aggregate: :sum
end

# Scope tabs: Alice is active (Acme), Bob inactive (Globex), Carol pending (no company)
class ScopedUsersTable < Infotable::Base
  query { User.all }
  per_page 1
  default_sort :name
  checkbox_column
  scope :all
  scope :active, default: true do |query| query.where(status: "active") end
  scope :others, label: "Not active" do |query| query.where.not(status: "active") end
  scope :company do |query, controller| query.where(company: controller.params[:company_of_user]) end
  column :name, sortable: true, searchable: true, editable: true
  column :status, filterable: true, filter_type: :select, filter_options: %w[active inactive pending]
  column :salary, type: :decimal, aggregate: :sum
end

class CountlessScopedTable < ScopedUsersTable
  countless
end

class UncountedScopedTable < ScopedUsersTable
  scope_counts false
end

# The query's own LIMIT picks the rows: the two oldest users of create_users (Bob 45, Alice 30), not Carol (22)
class OldestUsersTable < Infotable::Base
  query { User.order(age: :desc).limit(2) }
  per_page 1
  checkbox_column
  scope :all
  scope :active do |query| query.where(status: "active") end
  scope :youngest do |query| query.reorder(:age).limit(1) end
  column :name, sortable: true, searchable: true
  column :status, filterable: true, filter_type: :select, filter_options: %w[active inactive pending]
  column :age, type: :integer, sortable: true, aggregate: :sum
end

class AllButFirstUsersTable < Infotable::Base
  query { User.order(:id).offset(1) }
  column :name
end

class OldestSqlUsersTable < Infotable::Base
  query_sql "SELECT u.* FROM users u ORDER BY u.age DESC LIMIT 2", model: User
  column :name, sortable: true
end

class LatestPostsTable < Infotable::Base
  query { Post.includes(:author).order(id: :desc).limit(2) }
  column :title
  column :author, value: ->(post) { post.author.name }
end

# A LIMIT next to a join: column SQL names the joined table (sql:, sort_sql:, a footer total)
class LatestAuthoredPostsTable < Infotable::Base
  query { Post.joins(:author).order(id: :desc).limit(3) }
  per_page 2
  checkbox_column
  column :title, searchable: true
  column :author, sql: "authors.name", filterable: true, searchable: true, value: ->(post) { post.author.name }
  column :author_id, type: :integer, sortable: true, sort_sql: "authors.name"
  column :followers, type: :integer, sql: "authors.followers_count", aggregate: :sum, value: ->(post) { post.author.followers_count }
end

class LatestEagerPostsTable < Infotable::Base
  query { Post.eager_load(:author).order(id: :desc).limit(2) }
  column :title
  column :author, sql: "authors.name", sortable: true, filterable: true, value: ->(post) { post.author.name }
end

# A LIMIT on a grouped query: the aggregate (virtual_sql:) filters, sorts and totals inside its rows
class TopAuthorsTable < Infotable::Base
  query { Author.left_joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n").order("posts_n DESC").limit(3) }
  per_page 2
  checkbox_column
  column :name, sortable: true
  column :posts_n, type: :integer, sortable: true, filterable: true, virtual: true, virtual_sql: "COUNT(posts.id)", aggregate: :sum
end

# Grouped by another column than the primary key: a row is a category, not a post
class TopCategoriesTable < Infotable::Base
  query { Post.group(:category).select("posts.category, COUNT(*) AS posts_n").order("posts_n DESC").limit(2) }
  column :category, sortable: true
  column :posts_n, type: :integer, virtual: true
end

# The query's own ORDER BY with a sort of the table's
class OrderedUsersTable < Infotable::Base
  query { User.order(age: :desc) }
  column :name, sortable: true
end

# balance is numeric(8,2): PostgreSQL refuses 10^6 and more (SQLite stores any number)
class BalanceEditTable < Infotable::Base
  query { User.all }
  edit_mode :both
  column :name, editable: true
  column :balance, type: :decimal, editable: true
end

# Batch actions the engine runs: hidden posts are outside the query, `if:` and the fields are checked
# again by the server
class BatchPostsTable < Infotable::Base
  query { Post.where.not(status: "hidden") }
  batch_actions do
    action :touch, handler: ->(posts) { posts.update_all(views_count: 1) }
    action :publish, if: ->(post) { post.status == "draft" }, handler: ->(posts) { posts.update_all(status: "published") }
    action :retitle, fields: { title: { required: true }, kind: { options: %w[news blog] }, notify: :checkbox },
                     handler: ->(posts, fields, controller) {
                       posts.update_all(title: fields[:title], category: fields[:kind], featured: fields[:notify] == "1")
                       "Retitled by #{controller.params[:who]}"
                     }
    action :refuse, handler: ->(_posts) { { alert: "Not today" } }
    action :export, url: "/posts/batch"
  end
  scope :all
  scope :drafts do |query| query.where(status: "draft") end
  column :title, searchable: true
  column :status, filterable: true, filter_type: :select, filter_options: %w[draft published]
end

class GuardedBatchTable < Infotable::Base
  query { Post.all }
  authorize { |controller| controller.params[:let_me_in] == "1" }
  batch_action :touch, handler: ->(posts) { posts.update_all(views_count: 1) }
  column :title
end
