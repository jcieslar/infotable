require "test_helper"

class ScopesTest < ActiveSupport::TestCase
  test "scope_for finds a scope by name and falls back to the default one" do
    table = build_table do
      scope :all
      scope :active, default: true do |query| query.where(status: "active") end
    end

    assert_equal :all, table.scope_for("all").name
    assert_equal :active, table.scope_for("active").name
    assert_equal :active, table.scope_for("nope").name
    assert_equal :active, table.scope_for("").name
    assert_equal :active, table.scope_for(nil).name
  end

  test "without default: true the first scope is the default; without scopes there is none" do
    assert_equal :all, build_table { scope :all; scope :active }.scope_for(nil).name
    assert_nil build_table.scope_for("all")
  end

  test "a scope narrows the query; the block gets the controller; no block means every row" do
    create_users
    controller = Struct.new(:params).new({ company: "Acme" })
    table = build_table do
      scope :all
      scope :mine do |query, ctrl| query.where(company: ctrl.params[:company]) end
    end

    assert_equal 3, table.scope_for("all").apply(User.all, controller).count
    assert_equal [ "Alice Smith" ], table.scope_for("mine").apply(User.all, controller).pluck(:name)
  end

  test "labels default to the humanized name" do
    table = build_table { scope :out_of_stock; scope :all, label: "Everything" }

    assert_equal [ "Out of stock", "Everything" ], table.scopes.map(&:label)
  end

  test "a scope name is defined once and only one scope is the default" do
    assert_raises(ArgumentError) { build_table { scope :all; scope :all } }
    assert_raises(ArgumentError) { build_table { scope :a, default: true; scope :b, default: true } }
  end

  test "subclasses inherit the scopes and can add their own" do
    parent = build_table { scope :all; scope :active, default: true }
    child = Class.new(parent) { scope :archived }

    assert_equal %i[all active archived], child.scopes.map(&:name)
    assert_equal :active, child.scope_for(nil).name
    assert_equal %i[all active], parent.scopes.map(&:name)
  end

  test "counts are on for a table with scopes unless scope_counts false or countless" do
    assert build_table { scope :all }.scope_counts?
    assert_not build_table.scope_counts?
    assert_not build_table { scope :all; scope_counts false }.scope_counts?
    assert_not build_table { scope :all; countless }.scope_counts?
  end
end
