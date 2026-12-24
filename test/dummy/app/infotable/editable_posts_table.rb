# The /editing page, modal: the pencil at the start of a row opens a form with every editable column
class EditablePostsTable < Infotable::Base
  query { Post.joins(:author).preload(:author) }

  edit_mode :modal

  column :id, label: "ID", type: :integer, sortable: true, pinned: :left
  column :title, label: "Title", sortable: true, width: "260px", editable: { required: true }
  column :author, label: "Author", sql: "authors.name", sortable: true, value: ->(post) { post.author.name }
  column :category, label: "Category", sortable: true,
                    editable: { options: %w[Technology Design Business Lifestyle Travel Food Health Education] }
  column :status, label: "Status", type: :badge, sortable: true, formatter: :badge,
                  formatter_options: { colors: { published: "green", draft: "yellow", archived: "gray" } },
                  editable: { options: %w[draft published archived] }
  column :featured, label: "Featured", type: :boolean, width: "110px", formatter: :boolean, editable: true
  column :reading_time, label: "Read time", type: :integer, editable: { input: { min: 1 } }
  column :published_at, label: "Published", type: :datetime, sortable: true, formatter: :date, editable: true

  per_page 10
  default_sort :id, :asc
  table_min_height "0px"
  table_max_height "none"
  url_state false
end
