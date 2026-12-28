# The /moderation page: batch actions the engine runs (handler:), one with an `if:`, one with a dialog
class ModerationPostsTable < Infotable::Base
  CATEGORIES = %w[Technology Design Business Lifestyle Travel Food Health Education].freeze

  query { Post.joins(:author).preload(:author) }

  batch_actions do
    action :feature, label: "Feature", color: :primary, handler: ->(posts) { posts.update_all(featured: true) }
    action :publish, label: "Publish", color: :success, if: ->(post) { post.status == "draft" },
                     handler: ->(posts) { posts.update_all(status: "published", published_at: Time.current) }
    action :move, label: "Move", confirm: "Move %{count} posts to another category?",
                  fields: { category: { as: :select, options: CATEGORIES, required: true }, note: :textarea },
                  handler: ->(posts, fields) { "Moved #{posts.update_all(category: fields[:category])} posts to #{fields[:category]}" }
    # Your own endpoint gets the ids (only the rows the `if:` accepts)
    action :archive, label: "Archive", url: "/posts/batch", method: :patch, if: ->(post) { post.status != "archived" }
  end

  scope :all
  scope :drafts do |query| query.where(status: "draft") end

  column :id, label: "ID", type: :integer, sortable: true
  column :title, label: "Title", sortable: true, searchable: true, width: "260px"
  column :author, label: "Author", sql: "authors.name", sortable: true, value: ->(post) { post.author.name }
  column :category, label: "Category", sortable: true, filterable: true, filter_type: :select, filter_options: CATEGORIES
  column :status, label: "Status", type: :badge, sortable: true, filterable: true, filter_type: :select,
                  filter_options: %w[draft published archived], formatter: :badge,
                  formatter_options: { colors: { published: "green", draft: "yellow", archived: "gray" } }
  column :featured, label: "Featured", type: :boolean, formatter: :boolean

  per_page 10
  default_sort :id, :asc
  table_min_height "0px"
  table_max_height "none"
  url_state false
end
