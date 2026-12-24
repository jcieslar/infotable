require "test_helper"

class EditingTest < ActiveSupport::TestCase
  def editor(name, **options)
    build_table { column name, **options }.columns.first[:editor]
  end

  test "editable: true picks the input from the column's type" do
    assert_equal :text, editor(:name, editable: true).as
    assert_equal :textarea, editor(:bio, type: :text, editable: true).as
    assert_equal :checkbox, editor(:active, type: :boolean, editable: true).as
    assert_equal :number, editor(:age, type: :integer, editable: true).as
    assert_equal :number, editor(:salary, type: :currency, editable: true).as
    assert_equal :date, editor(:born_on, type: :date, editable: true).as
    assert_equal :datetime, editor(:created_at, type: :datetime, editable: true).as
    assert_equal :text, editor(:status, type: :badge, editable: true).as
  end

  test "a column with filter_options is edited with a select of those options" do
    options = -> { %w[a b] }
    editor = editor(:status, filter_type: :select, filter_options: options, editable: true)

    assert_equal :select, editor.as
    assert_same options, editor.options
  end

  test "editable: Hash sets the input, its options, the attribute and extra HTML attributes" do
    editor = editor(:headline, editable: { as: :select, options: %w[draft published], attribute: :title, required: true, input: { autofocus: true } })

    assert_equal Infotable::Editor.new(attribute: :title, as: :select, options: %w[draft published], input: { autofocus: true, required: true }), editor
    assert_predicate editor.input, :frozen?
    assert_equal :name, editor(:name, editable: { input: { maxlength: 120 } }).attribute
  end

  test "columns without editable: have no editor" do
    table = build_table do
      column :name
      column :email, editable: false
    end

    assert_equal [ nil, nil ], table.columns.map { _1[:editor] }
    assert_empty table.editable_columns
    refute_predicate table, :inline_editing?
    refute_predicate table, :modal_editing?
  end

  test "mistakes in editable: fail when the table is defined" do
    assert_raises(ArgumentError) { editor(:name, editable: { as: :wysiwyg }) }
    assert_raises(ArgumentError) { editor(:name, editable: { as: :text, maxlength: 10 }) }
    assert_raises(ArgumentError) { editor(:name, editable: { as: :select }) }
    assert_raises(ArgumentError) { editor(:name, editable: { options: "a,b" }) }
    assert_raises(ArgumentError) { editor(:name, editable: { input: "maxlength=3" }) }
    assert_raises(ArgumentError) { editor(:name, editable: "yes") }
  end

  test "virtual, value: and action columns need attribute: to be editable" do
    assert_raises(ArgumentError) { editor(:posts_n, virtual: true, editable: true) }
    assert_raises(ArgumentError) { editor(:author, value: ->(post) { post.author.name }, editable: true) }
    assert_raises(ArgumentError) { editor(:actions, type: :action, editable: true) }

    assert_equal :author_name, editor(:author, value: ->(post) { post.author_name }, editable: { attribute: :author_name }).attribute
  end

  test "edit_mode is inline by default, modal or both when set, and rejects anything else" do
    table = build_table { column :name, editable: true }
    assert_equal :inline, table.edit_mode_value
    assert_predicate table, :inline_editing?
    refute_predicate table, :modal_editing?

    table.edit_mode :modal
    refute_predicate table, :inline_editing?
    assert_predicate table, :modal_editing?

    table.edit_mode :both
    assert_predicate table, :inline_editing?
    assert_predicate table, :modal_editing?

    assert_raises(ArgumentError) { table.edit_mode :popup }
  end

  test "authorize_edit gets the controller and the record; without it every row is editable" do
    table = build_table { column :name, editable: true }
    assert table.edit_authorized?(:controller, :record)

    seen = nil
    table.authorize_edit { |controller, record| seen = [ controller, record ]; record == :mine }
    assert table.edit_authorized?(:controller, :mine)
    assert_equal [ :controller, :mine ], seen
    refute table.edit_authorized?(:controller, :theirs)
  end

  test "update_record calls record.update by default and on_update when set" do
    user = User.create!(name: "Ann", email: "ann@example.com")
    table = build_table { column :name, editable: true }

    assert table.update_record(user, { "name" => "Anna" }, :controller)
    assert_equal "Anna", user.reload.name
    refute table.update_record(user, { "name" => "" }, :controller)
    assert_predicate user.errors[:name], :any?

    calls = []
    table.on_update { |record, attributes, controller| calls << [ record, attributes, controller ]; nil }
    refute table.update_record(user, { "name" => "Bea" }, :controller)
    assert_equal [ [ user, { "name" => "Bea" }, :controller ] ], calls
    assert_equal "Anna", user.reload.name
  end

  test "a subclass inherits editors, edit_mode, authorize_edit and on_update without changing its parent" do
    parent = build_table do
      column :name, editable: true
      edit_mode :both
      authorize_edit { |_controller, record| record == :ok }
      on_update { |_record, _attributes, _controller| :parent }
    end
    child = Class.new(parent)

    assert_equal parent.columns.first[:editor], child.columns.first[:editor]
    assert_equal :both, child.edit_mode_value
    refute child.edit_authorized?(nil, :nope)
    assert child.update_record(nil, {}, nil)

    child.edit_mode :modal
    child.authorize_edit { true }
    child.column :email, editable: true

    assert_equal :both, parent.edit_mode_value
    refute parent.edit_authorized?(nil, :nope)
    assert_equal [ :name ], parent.editable_columns.map { _1[:name] }
    assert_equal [ :name, :email ], child.editable_columns.map { _1[:name] }
  end
end
