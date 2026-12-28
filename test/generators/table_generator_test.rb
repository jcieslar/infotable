require "test_helper"
require "rails/generators/test_case"
require "generators/infotable/table/table_generator"

class TableGeneratorTest < Rails::Generators::TestCase
  tests Infotable::Generators::TableGenerator
  destination File.expand_path("../tmp/table_generator", __dir__)

  setup { prepare_destination }

  def generated(path)
    File.read(File.join(destination_root, path))
  end

  # Evaluates the generated table under a throwaway name (the dummy app already has a UsersTable)
  def load_table(source, name)
    mod = Module.new
    mod.module_eval(source.sub(/class \S+ </, "class #{name} <"), "generated_#{name}.rb")
    mod.const_get(name)
  end

  test "writes app/infotable/<model>s_table.rb with the model's columns" do
    run_generator %w[User]

    assert_file "app/infotable/users_table.rb" do |content|
      assert_match(/class UsersTable < Infotable::Base/, content)
      assert_match(/query \{ User\.all \}/, content)
      assert_match(/column :name,\n\s+type: :string,\n\s+sortable: true,\n\s+searchable: true,\n\s+filterable: true,\n\s+filter_type: :text/, content)
      assert_match(/column :age,\n\s+type: :integer/, content)
      assert_match(/default_sort :created_at, :desc/, content)
      assert_nothing_raised { RubyVM::InstructionSequence.compile(content) }
    end
  end

  test "the primary key is sortable but hidden and not filterable" do
    run_generator %w[User]

    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedUsersTable")
    id = table.columns.find { _1[:name] == :id }
    assert_equal [ true, false, false ], [ id[:sortable], id[:filterable], id[:visible] ]
  end

  test "maps column types to types and filters" do
    run_generator %w[Product]
    table = load_table(generated("app/infotable/products_table.rb"), "GeneratedProductsTable")
    by_name = table.columns.index_by { _1[:name] }

    assert_equal :boolean, by_name[:active][:type]
    assert_equal :boolean, by_name[:active][:filter_type]
    assert_equal :decimal, by_name[:price][:type]
    assert_equal :number, by_name[:price][:filter_type]
    assert_equal :date, by_name[:manufactured_date][:type]
    assert_equal :datetime, by_name[:created_at][:type]
    assert_equal :date, by_name[:created_at][:filter_type]
  end

  test "the generated table builds a working query that filters and sorts" do
    create_users
    run_generator %w[User]
    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedUsersQueryTable")

    result = filter(table, { "name" => { "op" => "contains", "value" => "alice" } })
    assert_equal [ "Alice Smith" ], result.map(&:name)
    assert_equal [ "Carol Jones", "Bob_100%", "Alice Smith" ], table.base_query.reorder(name: :desc).map(&:name)
  end

  test "--only and --skip choose the columns" do
    run_generator %w[User --only=id name email --skip=email]

    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedOnlyTable")
    assert_equal %i[id name], table.columns.map { _1[:name] }
  end

  test "--theme sets the table's theme, and the default theme needs no line" do
    run_generator %w[User --theme=compact]
    assert_equal :compact, load_table(generated("app/infotable/users_table.rb"), "GeneratedCompactTable").table_theme.name

    prepare_destination
    run_generator %w[User --theme=default]
    assert_no_match(/^\s+theme /, generated("app/infotable/users_table.rb"))
  end

  test "--editable marks columns editable (never the primary key) and --edit-mode sets the mode" do
    run_generator %w[User --editable=id name age --edit-mode=both]
    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedEditableTable")

    assert_equal %i[age name], table.editable_columns.map { _1[:name] }.sort
    assert_equal :number, table.columns.find { _1[:name] == :age }[:editor].as
    assert_equal :both, table.edit_mode_value

    prepare_destination
    run_generator %w[User --editable=name --edit-mode=inline]
    assert_no_match(/edit_mode/, generated("app/infotable/users_table.rb"))
  end

  test "--aggregate adds footer totals and skips unknown functions" do
    run_generator %w[User --aggregate=salary:sum age:avg name:median]
    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedTotalsTable")

    assert_equal({ salary: :sum, age: :avg }, table.aggregate_columns.to_h { [ _1[:name], _1[:aggregate] ] })
  end

  test "--partial, --row-detail and --live-updates set up the row features" do
    run_generator [ "User", "--partial=status:users/status_cell", "name:", "--row-detail=main_app.details_user_path(record)", "--live-updates" ]
    source = generated("app/infotable/users_table.rb")
    table = load_table(source, "GeneratedRowsTable")

    assert_equal({ status: "users/status_cell" }, table.columns.select { _1[:partial] }.to_h { [ _1[:name], _1[:partial] ] })
    assert_match(/^  row_detail \{ \|record\| main_app\.details_user_path\(record\) \}$/, source)
    assert table.row_detail?
    assert table.live_updates?
  end

  test "--export-formats and --max-export-rows set the export button's formats and limit" do
    run_generator %w[User --export-formats=csv xlsx pdf json --max-export-rows=50000]
    content = generated("app/infotable/users_table.rb")
    table = load_table(content, "GeneratedExportTable")

    assert_match(/^  export_formats :csv, :xlsx, :json$/, content)
    assert_match(/^  max_export_rows 50_000$/, content)
    assert_equal %i[csv xlsx json], table.export_format_list.map(&:name)
    assert_equal 50_000, table.max_export_rows_value
  end

  test "CSV alone, the default, writes no export lines" do
    run_generator %w[User --export-formats=csv]

    assert_no_match(/export_formats|max_export_rows/, generated("app/infotable/users_table.rb"))
  end

  test "leaves out secrets" do
    model = Class.new(ApplicationRecord) do
      self.table_name = "users"
      def self.name = "SecretUser"
    end
    Object.const_set(:SecretUser, model)
    model.define_singleton_method(:columns) do
      super() + [ ActiveRecord::ConnectionAdapters::Column.new("password_digest", nil, ActiveRecord::Type::Value.new.then { ActiveRecord::ConnectionAdapters::SqlTypeMetadata.new(sql_type: "varchar", type: :string) }) ]
    end
    run_generator %w[SecretUser]

    assert_no_match(/password_digest/, generated("app/infotable/secret_users_table.rb"))
  ensure
    Object.send(:remove_const, :SecretUser) if Object.const_defined?(:SecretUser)
  end

  test "turns enums into select filters with their values" do
    model = Class.new(ApplicationRecord) do
      self.table_name = "users"
      enum :status, { active: "active", inactive: "inactive", pending: "pending" }, default: "active"
      def self.name = "EnumUser"
    end
    Object.const_set(:EnumUser, model)
    run_generator %w[EnumUser]

    content = generated("app/infotable/enum_users_table.rb")
    assert_match(/column :status,\n\s+type: :badge,.*filter_type: :select,\n\s+filter_options: %w\[active inactive pending\]/m, content)
  ensure
    Object.send(:remove_const, :EnumUser) if Object.const_defined?(:EnumUser)
  end

  test "--scopes=<enum> adds a tab per value, and skips a column that is not an enum" do
    model = Class.new(ApplicationRecord) do
      self.table_name = "users"
      enum :status, { active: "active", inactive: "inactive", pending: "pending" }, default: "active"
      def self.name = "ScopedEnumUser"
    end
    Object.const_set(:ScopedEnumUser, model)
    run_generator %w[ScopedEnumUser --only=name status --scopes=status]
    table = load_table(generated("app/infotable/scoped_enum_users_table.rb"), "GeneratedScopedTable")

    assert_equal %i[all active inactive pending], table.scopes.map(&:name)
    assert_equal User.where(status: "pending").to_a, table.scope_for("pending").apply(model.all, nil).map { User.find(_1.id) }
    assert_match(/^\n  scope :all\n  scope :active do \|query\| query.where\(status: "active"\) end\n/, generated("app/infotable/scoped_enum_users_table.rb"))

    prepare_destination
    run_generator %w[ScopedEnumUser --scopes=name]
    assert_no_match(/scope :/, generated("app/infotable/scoped_enum_users_table.rb"))
  ensure
    Object.send(:remove_const, :ScopedEnumUser) if Object.const_defined?(:ScopedEnumUser)
  end

  test "--theme-switcher lets users pick the density" do
    run_generator %w[User --only=name --theme-switcher]
    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedSwitcherTable")

    assert_equal %i[compact default comfortable], table.theme_switcher_themes
  end

  test "--batch-actions writes an action the engine runs for each name, its handler left to write" do
    run_generator [ "User", "--only=name", "--batch-actions", "archive", "Mark read" ]
    table = load_table(generated("app/infotable/users_table.rb"), "GeneratedBatchTable")

    assert_equal %i[archive mark_read], table.batch_action_list.map(&:name)
    archive = table.find_batch_action(:archive)
    assert archive.handled?
    assert_equal "Archive %{count} rows?", archive.confirm
    assert_raises(NotImplementedError) { archive.call(User.none, {}, nil) }
  end

  test "namespaced models go into a matching folder and module" do
    module_name = "GenSpace"
    Object.const_set(module_name, Module.new)
    GenSpace.const_set(:Product, Class.new(ApplicationRecord) { self.table_name = "products" })
    run_generator %w[GenSpace::Product]

    assert_file "app/infotable/gen_space/products_table.rb", /class GenSpace::ProductsTable < Infotable::Base/
  ensure
    Object.send(:remove_const, :GenSpace) if Object.const_defined?(:GenSpace)
  end

  test "a belongs_to becomes an association column in place of its foreign key" do
    run_generator %w[Comment]

    content = generated("app/infotable/comments_table.rb")
    assert_no_match(/column :(author|post)_id/, content)
    assert_match(/column :post,\n\s+association: true,\n\s+sortable: true,\n\s+searchable: true,\n\s+filterable: true\n/, content)

    Comment.create!(post: Post.create!(author: Author.create!(name: "Amy"), title: "hello"), author: Author.create!(name: "Zed"), body: "hi")
    table = load_table(content, "GeneratedCommentsTable")
    result = Infotable::TableQuery.new(table, ActionController::Parameters.new(search: "hello", sort: "author:desc"), nil)
    assert_equal [ "hello" ], result.relation.map { table.cell_value(_1, table.columns.find { |col| col[:name] == :post }) }
  end

  test "--partial works on an association column, named after the association" do
    run_generator %w[Comment --only=body author --partial=author:authors/badge]
    assert_match(/column :author,\n\s+association: true,.*?filterable: true,\n\s+partial: "authors\/badge"\n/m, generated("app/infotable/comments_table.rb"))
  end

  test "--only and --skip name the association or its foreign key" do
    run_generator %w[Comment --only=body author]
    content = generated("app/infotable/comments_table.rb")
    assert_match(/column :author,\n\s+association: true/, content)
    assert_no_match(/column :post\b/, content)

    run_generator %w[Comment --skip=post_id --force]
    assert_no_match(/column :post\b/, generated("app/infotable/comments_table.rb"))
  end

  test "unknown models produce an empty table to fill in" do
    output = run_generator %w[Spaceship]

    assert_match(/Spaceship not found/, output)
    assert_file "app/infotable/spaceships_table.rb" do |content|
      assert_match(/class SpaceshipsTable < Infotable::Base/, content)
      assert_no_match(/^\s+column :/, content)
      assert_nothing_raised { RubyVM::InstructionSequence.compile(content) }
      assert_match(/TODO: Spaceship was not found/, content)
    end
  end
end
