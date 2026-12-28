require "test_helper"

class BatchActionsDslTest < ActiveSupport::TestCase
  test "disabled by default" do
    t = build_table
    assert_not t.checkbox_enabled?
    assert_empty t.batch_action_list
  end

  test "checkbox_column enables checkboxes without actions" do
    assert build_table { checkbox_column }.checkbox_enabled?
    assert_not build_table { checkbox_column enabled: false }.checkbox_enabled?
  end

  test "batch_actions enables checkboxes and normalises actions" do
    t = build_table do
      batch_actions do
        action :archive, url: "/a", method: :PATCH
        action :delete, label: "Remove", url: "/d", method: :delete, confirm: "Sure %{count}?", color: "danger"
      end
    end
    assert t.checkbox_enabled?
    archive = t.batch_action_list.first
    assert_equal [ :archive, "Archive", "/a", :patch, nil, :default ], archive.to_h.values_at(:name, :label, :url, :http_method, :confirm, :color)
    assert_not archive.handled?
    assert_equal [ :delete, "Remove", :danger, "Sure %{count}?" ], t.batch_action_list.last.to_h.values_at(:name, :label, :color, :confirm)
  end

  test "a handler: action is run by the engine with a POST" do
    handler = ->(records) { records }
    action = build_table { batch_action :archive, handler: handler }.find_batch_action("archive")

    assert action.handled?
    assert_equal [ nil, :post, handler ], [ action.url, action.http_method, action.handler ]
  end

  test "batch_action adds to the list, a name used twice is an error" do
    t = build_table do
      batch_actions { action :a, url: "/a" }
      batch_action :b, handler: ->(records) { }
    end
    assert_equal %i[a b], t.batch_action_list.map(&:name)
    assert_raises(ArgumentError) { t.batch_action :a, handler: ->(records) { } }
    assert_raises(ArgumentError) { build_table { batch_actions { action :x, url: "/x"; action :x, url: "/y" } } }
  end

  test "invalid definitions are rejected" do
    [
      -> { action :x, url: "/x", method: :trace },
      -> { action :x, url: "" },
      -> { action :x, url: ->(ids) { "/x" } },
      -> { action :x, url: "/x", color: :neon },
      -> { action :x },
      -> { action :x, url: "/x", handler: ->(records) { } },
      -> { action :x, handler: "archive" },
      -> { action :x, handler: ->(records) { }, method: :patch },
      -> { action :x, url: "/x", if: true },
      -> { action :x, url: "/x", unless: ->(record) { } },
      -> { action :x, url: "/x", fields: [ :reason ] },
      -> { action :x, url: "/x", fields: { reason: :color } },
      -> { action :x, url: "/x", fields: { reason: { as: :select } } },
      -> { action :x, url: "/x", fields: { reason: { as: :select, options: "a b" } } },
      -> { action :x, url: "/x", fields: { reason: { placeholder: "Why?" } } }
    ].each do |definition|
      assert_raises(ArgumentError) { build_table { batch_actions(&definition) } }
    end
  end

  test "fields: an input type, or a Hash with as, label, options and required" do
    action = Infotable::BatchAction.build(:move, handler: ->(records) { }, fields: {
      note: :textarea, category: { options: %w[a b], required: true }, notify: { as: :checkbox, label: "Tell the authors" }
    })

    assert action.dialog?
    assert_equal [ [ :note, :textarea, "Note", false ], [ :category, :select, "Category", true ], [ :notify, :checkbox, "Tell the authors", false ] ],
                 action.fields.map { [ _1.name, _1.as, _1.label, _1.required ] }
  end

  test "a field refuses a blank required value and a select value it does not offer" do
    category, notify = Infotable::BatchAction.build(:move, handler: ->(records) { }, fields: {
      category: { options: %w[a b], required: true }, notify: { as: :checkbox, required: true }
    }).fields

    assert_equal :blank, category.error("", %w[a b])
    assert_equal :inclusion, category.error("c", %w[a b])
    assert_nil category.error("a", %w[a b])
    assert_equal :blank, notify.error("0")
    assert_nil notify.error("1")
  end

  test "field_values keeps the fields' plain values, an unticked checkbox is 0" do
    action = Infotable::BatchAction.build(:move, handler: ->(records) { }, fields: { note: :text, notify: :checkbox, size: :number })
    values = action.field_values(ActionController::Parameters.new(note: "hi", size: 3, admin: "1", notify: nil))

    assert_equal({ "note" => "hi", "notify" => "0", "size" => "3" }, values)
    assert_equal "hi", values[:note]
    assert_equal({ "note" => nil, "notify" => "0", "size" => nil }, action.field_values(ActionController::Parameters.new(note: [ "x" ], size: { a: 1 })))
    assert_equal({ "note" => nil, "notify" => "0", "size" => nil }, action.field_values(nil))
  end

  test "if: and handler: get as many arguments as they take" do
    one = Infotable::BatchAction.build(:x, if: ->(post) { post.status == "draft" }, handler: ->(records) { records })
    two = Infotable::BatchAction.build(:y, if: ->(post, controller) { controller == :admin }, handler: ->(records, fields, controller) { [ records, fields, controller ] })
    block = Infotable::BatchAction.build(:z, if: proc { |post| post.title.present? }, handler: proc { |records, fields| fields })

    assert one.applies_to?(Post.new(status: "draft"))
    assert_not one.applies_to?(Post.new(status: "published"))
    assert two.applies_to?(Post.new, :admin)
    assert_not two.applies_to?(Post.new, :guest)
    assert block.applies_to?(Post.new(title: "t"), :admin)
    assert_equal :records, one.call(:records, {}, :controller)
    assert_equal [ :records, { a: 1 }, :controller ], two.call(:records, { a: 1 }, :controller)
    assert_equal({ a: 1 }, block.call(:records, { a: 1 }, :controller))
  end

  test "checkbox_value uses id_method" do
    t = build_table { checkbox_column id_method: :email }
    assert_equal "a@x.io", t.checkbox_value(User.new(id: 1, email: "a@x.io"))
  end

  test "settings are per table and inherited by subclasses" do
    a = build_table { batch_actions { action :x, url: "/x" } }
    assert_not build_table.checkbox_enabled?
    child = Class.new(a)
    assert_equal [ :x ], child.batch_action_list.map(&:name)
    child.batch_action :y, url: "/y"
    assert_equal %i[x y], child.batch_action_list.map(&:name)
    assert_equal [ :x ], a.batch_action_list.map(&:name)
  end
end

class BatchSelectionTest < ActiveSupport::TestCase
  test "ids from a JSON array or a comma-joined field, anything else dropped" do
    assert_equal Set["1", "2"], Infotable::BatchSelection.parse(ids: [ "1", 2, "1", "", nil, [ "3" ], { a: 1 } ]).ids
    assert_equal Set["4", "5"], Infotable::BatchSelection.parse(ids: "4, 5").ids
    assert_empty Infotable::BatchSelection.parse({}).ids
  end

  test "all: true is every matching row except some" do
    selection = Infotable::BatchSelection.parse(all: true, except: [ "3" ], ids: [ "9" ])

    assert selection.all?
    assert selection.include?("1")
    assert_not selection.include?("3")
    assert Infotable::BatchSelection.parse(all: "true").all?
    assert_not Infotable::BatchSelection.parse(all: "1", ids: [ "1" ]).all?
  end
end

class BatchActionTargetTest < ActiveSupport::TestCase
  setup do
    author = Author.create!(name: "A")
    @draft, @published, @other_draft = [ "draft", "published", "draft" ].map.with_index { |status, i| Post.create!(author: author, title: "p#{i}", status: status) }
    @table = build_table { query { Post.all } }
  end

  def target(action, selection, query: Post.all, table: @table)
    action.target(table, query, Infotable::BatchSelection.parse(selection))
  end

  def action(**options)
    Infotable::BatchAction.build(:x, handler: ->(records) { }, **options)
  end

  test "the named rows of the query, as a relation by primary key" do
    result = target(action, { ids: [ @draft.id, @published.id ] })

    assert_equal [ @draft, @published ].sort, result.records.to_a.sort
    assert_equal [ 2, 2 ], [ result.size, result.selected ]
  end

  test "ids outside the query are not rows of the table" do
    result = target(action, { ids: [ @draft.id, @published.id ] }, query: Post.where(status: "draft"))

    assert_equal [ @draft ], result.records.to_a
  end

  test "every row of the query except some" do
    result = target(action, { all: true, except: [ @published.id.to_s ] })

    assert_equal [ @draft, @other_draft ].sort, result.records.to_a.sort
  end

  test "if: keeps the rows it accepts and counts the others as selected" do
    result = target(action(if: ->(post) { post.status == "draft" }), { all: true })

    assert_equal [ @draft, @other_draft ].sort, result.records.to_a.sort
    assert_equal [ 2, 3 ], [ result.size, result.selected ]
  end

  test "an id method that is not a column picks the rows in Ruby" do
    table = build_table { query { Post.all }; checkbox_column id_method: :to_param }
    result = target(action, { ids: [ @published.to_param ] }, table: table)

    assert_equal [ @published ], result.records.to_a
    assert_equal [ 1, 1 ], [ result.size, result.selected ]
  end

  test "an id method column other than the key" do
    table = build_table { query { Post.all }; checkbox_column id_method: :title }

    assert_equal [ @published ], target(action, { ids: [ "p1" ] }, table: table).records.to_a
  end

  test "a grouped query reads its rows" do
    table = AuthorStatsTable
    other = Author.create!(name: "B")
    result = target(action, { ids: [ other.id ] }, query: table.base_query, table: table)

    assert_equal [ other ], result.records.to_a
  end

  test "batch_scope re-checks a url: action's ids for its endpoint" do
    table = build_table do
      query { |controller| Post.where(author: controller) }
      batch_actions { action :publish, url: "/publish", if: ->(post) { post.status == "draft" } }
    end
    stranger = Post.create!(author: Author.create!(name: "B"), title: "x", status: "draft")

    assert_equal [ @draft ], table.batch_scope(:publish, [ @draft.id, @published.id, stranger.id ].map(&:to_s), @draft.author).to_a
    assert_raises(ArgumentError) { table.batch_scope(:nope, [], nil) }
  end
end
