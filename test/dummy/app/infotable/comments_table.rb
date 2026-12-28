# ============================================================================
# COMMENTS TABLE - Demonstrates a computed column with filtering and sorting
# ============================================================================
#
# author_total_comments comes from a subquery in the SELECT. A subquery has one value per row
# (it is not an aggregate of a GROUP BY), so the column gives it as `sql:`: filters go in WHERE
# and sorting uses the same expression. An aggregate of a grouped query takes `virtual: true`
# and `virtual_sql:` instead (filters in HAVING). See docs/virtual_columns.md.
# ============================================================================

class CommentsTable < Infotable::Base
  # Data source (the post and author columns preload their associations themselves)
  # INCLUDES VIRTUAL COLUMN: author_total_comments (aggregate count via subquery)
  query do
    Comment.select(
      "comments.*",
      # ⭐ Virtual column - Total comments by this author across all posts
      "(SELECT COUNT(*) FROM comments AS c WHERE c.author_id = comments.author_id) AS author_total_comments"
    )
  end

  # Showcase: Relational data table with mixed column types
  column :id,
    label: "ID",
    type: :integer,
    width: "60px",
    sortable: true,
    visible: false

  column :post,
    label: "Post",
    type: :string,
    width: "300px",
    association: true,           # labelled by posts.title; the filter lists at most 100 posts
    filter_options_limit: 100,
    sortable: true,
    searchable: true,
    filterable: true,
    visible: true,
    formatter: ->(value, record) {
      post_title = record.post.title.truncate(45)
      "<span class='text-sm text-gray-700'>#{h(post_title)}</span>".html_safe
    }

  column :author,
    label: "Commenter",
    type: :string,
    width: "180px",
    association: true,
    sortable: true,
    searchable: true,
    filterable: true,
    visible: true,
    formatter: ->(value, record) {
      author_name = record.author.name
      if record.author.verified
        "#{h(author_name)} <span class='text-xs text-green-600'>✓</span>".html_safe
      else
        author_name
      end
    }

  column :body,
    label: "Comment",
    type: :text,  # Uses default 300px width
    searchable: true,
    visible: true,
    formatter: ->(value, record) {
      truncated = value.truncate(80)
      "<span class='text-sm'>#{h(truncated)}</span>".html_safe
    }

  column :status,
    label: "Status",
    type: :badge,  # Uses default 120px width
    sortable: true,
    filterable: true,
    filter_type: :select,
    filter_options: [ "approved", "pending", "spam" ],
    visible: true,
    formatter: {
      type: :badge,
      options: {
        colors: {
          "approved" => "green",
          "pending" => "yellow",
          "spam" => "red"
        }
      }
    }

  column :flagged,
    label: "Flagged",
    type: :boolean,  # Uses default 80px width
    sortable: true,
    filterable: true,
    filter_type: :select,
    filter_options: [ [ "Yes", true ], [ "No", false ] ],
    visible: true,
    formatter: ->(value, record) {
      if value
        '<span class="inline-flex items-center px-2 py-1 rounded text-xs font-medium bg-red-100 text-red-800">🚩 Flagged</span>'.html_safe
      else
        '<span class="text-gray-400 text-xs">-</span>'.html_safe
      end
    }

  column :likes_count,
    label: "Likes",
    type: :integer,  # Uses default 100px width
    sortable: true,
    visible: true,
    formatter: ->(value, record) {
      count = value || 0
      if count > 0
        "👍 #{count}"
      else
        "-"
      end
    }

  # ⭐ VIRTUAL COLUMN EXAMPLE - Computed via subquery
  # This demonstrates filtering and sorting on aggregated data
  column :author_total_comments,
    label: "Author's Total",
    type: :integer,
    width: "140px",
    sortable: true,        # ✅ Can sort by this aggregate
    filterable: true,      # ✅ Can filter - in WHERE, through sql:
    filter_type: :number,  # Number range filter (from/to)
    virtual: true,         # Computed column (value comes from the SELECT alias)
    sql: "(SELECT COUNT(*) FROM comments AS c WHERE c.author_id = comments.author_id)", # row-level expression => WHERE (a subquery is not an aggregate, so no HAVING)
    visible: true,
    formatter: ->(value, record) {
      count = value || 0
      color_class = if count > 50
        "bg-purple-100 text-purple-800 border-purple-200"
      elsif count > 20
        "bg-blue-100 text-blue-800 border-blue-200"
      elsif count > 5
        "bg-green-100 text-green-800 border-green-200"
      else
        "bg-gray-100 text-gray-600 border-gray-200"
      end
      "<span class='inline-flex items-center px-2 py-0.5 rounded text-xs font-medium border #{color_class}'>#{count} comments</span>".html_safe
    }

  column :created_at,
    label: "Posted",
    type: :datetime,  # Uses default 180px width
    sortable: true,
    filterable: true,
    filter_type: :date,
    visible: true,
    formatter: ->(value, record) {
      time_ago = ((Time.now - value) / 3600).round
      if time_ago < 1
        "Just now"
      elsif time_ago < 24
        "#{time_ago}h ago"
      elsif time_ago < 168
        "#{(time_ago / 24).round}d ago"
      else
        value.strftime("%b %d, %Y")
      end
    }

  column :actions,
    label: "Actions",
    type: :action,  # Uses default 100px width
    visible: true,
    formatter: :action,
    formatter_options: {
      actions: [
        {
          label: "View",
          url: ->(record) { "#comment-#{record.id}" },
          color: "primary"
        },
        {
          label: "Edit",
          url: ->(record) { "#edit-comment-#{record.id}" }
        },
        {
          label: "Delete",
          url: ->(record) { "#delete-comment-#{record.id}" },
          method: :delete,
          color: "danger",
          confirm: "Are you sure?"
        }
      ]
    }

  # Table settings
  per_page 30
  per_page_options [ 10, 30, 50, 100 ]
  default_sort :created_at, :desc
  table_min_height "450px"
  table_max_height "650px"

  # Row link - make entire row clickable
  # Click on row to view comment (Cmd/Ctrl+Click to open in new tab)
  row_link ->(record) { "#comment-#{record.id}" }

  # The click first fires `infotable:row-click` on the row (preventDefault() keeps the link
  # from being followed); row_class / row_data decorate the row; the <tr> gets id="comment_<id>"
  row_click
  row_class ->(record) { "bg-amber-50/60" if record.flagged }
  row_data ->(record) { { comment_id: record.id, author_id: record.author_id } }
end
