require "test_helper"

class AssociationColumnTest < ActiveSupport::TestCase
  setup do
    @zed = Author.create!(name: "Zed", email: "zed@example.com")
    @amy = Author.create!(name: "Amy", email: "amy@example.com")
    @nobody = Author.create!(name: "Nobody", email: "nobody@example.com") # wrote nothing
    Post.create!(author: @zed, title: "one")
    Post.create!(author: @amy, title: "two")
    Post.create!(author: @amy, title: "three")
    @table = build_table(Post) { column :author, association: true, sortable: true, searchable: true, filterable: true }
  end

  def column(table = @table) = table.columns.first

  def titles(table = @table, **params)
    Infotable::TableQuery.new(table, ActionController::Parameters.new(params), nil).relation.pluck(:title)
  end

  test "an association column is a select filter that preloads its association" do
    assert_equal :select, column[:filter_type]
    assert_equal [ :author ], @table.preloads
    assert_equal({ name: :author, label: nil }, column[:association])
  end

  test "the cell shows the associated record's name, or the attribute given as label" do
    post = Post.find_by!(title: "one")
    assert_equal "Zed", @table.cell_value(post, column)

    by_email = build_table(Post) { column :writer, association: { name: :author, label: :email } }
    assert_equal "zed@example.com", by_email.cell_value(post, column(by_email))
  end

  test "the label is the first of name, title, label and email the model has" do
    comment = Comment.create!(post: Post.find_by!(title: "two"), author: @zed, body: "hi")
    table = build_table(Comment) { column :post, association: true }
    assert_equal "two", table.cell_value(comment, column(table))
  end

  test "the filter compares the foreign key with the chosen records" do
    assert_equal %w[two three], filter(@table, "author" => { "value" => @amy.id.to_s }).order(:id).pluck(:title)
    assert_equal %w[one], filter(@table, "author" => { "op" => "not_in", "value" => [ @amy.id.to_s ] }).pluck(:title)
  end

  test "ids the foreign key cannot hold match nothing instead of raising" do
    [ "abc", "9" * 40, "1 OR 1=1", "1); DROP TABLE posts;--" ].each do |id|
      assert_empty filter(@table, "author" => { "value" => id }).to_a, id
    end
    assert_equal 3, Post.count
  end

  test "sort and search use the label without a join in the table's query" do
    assert_equal %w[two three one], titles(sort: "author:asc")
    assert_equal %w[one two three], titles(sort: "author:desc")
    assert_equal %w[one], titles(search: "ze")
    assert_equal %w[two three].sort, titles(search: "AMY").sort
  end

  test "sort, search and filter work next to the query's own join of the same table" do
    table = build_table(Post) do
      query { Post.joins(:author).where(authors: { name: %w[Zed Amy] }) }
      column :author, association: true, sortable: true, searchable: true, filterable: true
    end
    assert_equal "one", titles(table, sort: "author:desc").first
    assert_equal %w[one], titles(table, search: "zed")
    assert_equal %w[one], titles(table, filters: { author: { value: @zed.id.to_s } })
  end

  test "a grouped query and query_sql work too" do
    grouped = build_table(Post) do
      query { Post.left_joins(:comments).group("posts.id").select("posts.*, COUNT(comments.id) AS comments_n") }
      column :author, association: true, sortable: true, searchable: true, filterable: true
    end
    raw = build_table(Post) do
      query_sql "SELECT * FROM posts WHERE title <> 'three'", model: Post
      column :author, association: true, sortable: true, searchable: true, filterable: true
    end

    [ grouped, raw ].each do |table|
      # Amy wrote two posts: a grouped query gets no primary-key tiebreaker, so their order is open
      first, *rest = titles(table, sort: "author:desc")
      assert_equal "one", first
      assert_includes rest.first(2), "two"
      assert_equal %w[one], titles(table, search: "zed", filters: { author: { value: @zed.id.to_s } })
      assert_equal [ [ "Amy", @amy.id ], [ "Zed", @zed.id ] ], Infotable::Association.new(Post, column(table)).options(table.base_query)
    end
  end

  test "a belongs_to of a table to itself" do
    mentee = self.class.const_set(:Mentee, Class.new(ApplicationRecord) { self.table_name = "authors" })
    mentee.belongs_to :mentor, class_name: mentee.name, foreign_key: :followers_count, optional: true
    @amy.update!(followers_count: @zed.id)
    @nobody.update!(followers_count: @amy.id)
    table = build_table(mentee) { column :mentor, association: true, sortable: true, searchable: true, filterable: true }
    names = ->(**params) { Infotable::TableQuery.new(table, ActionController::Parameters.new(params), nil).relation.pluck(:name) }

    assert_equal %w[Amy], names.(search: "zed")
    assert_equal %w[Amy], names.(filters: { mentor: { value: @zed.id.to_s } })
    assert_equal %w[Nobody Amy], names.(sort: "mentor:asc") - %w[Zed] # Zed has no mentor: NULL sorts first or last by database
  ensure
    self.class.send(:remove_const, :Mentee) if self.class.const_defined?(:Mentee, false)
  end

  test "a row without the associated record has an empty cell" do
    comment_table = build_table(Comment) { column :author, association: true }
    comment = Comment.new(author: nil)
    assert_nil comment_table.cell_value(comment, column(comment_table))
  end

  test "cells read the preloaded association, one query for all rows" do
    records = Infotable::TableQuery.new(@table, ActionController::Parameters.new, nil).relation.to_a
    assert_no_queries { records.each { @table.cell_value(_1, column) } }
  end

  test "mistakes in the definition fail when the table is defined" do
    assert_raises(ArgumentError) { build_table(Post) { column :author, association: { lable: :name } } }
    assert_raises(ArgumentError) { build_table(Post) { column :author, association: true, filter_type: :text } }
    assert_raises(ArgumentError) { build_table(Post) { column :author, association: "author" } }
  end

  test "a column that is not a belongs_to of the model, or a label that is not a column, fails on use" do
    not_belongs_to = build_table(Post) { column :comments, association: true, filterable: true }
    error = assert_raises(ArgumentError) { filter(not_belongs_to, "comments" => { "value" => "1" }).to_a }
    assert_match(/belongs_to/, error.message)

    no_such_label = build_table(Post) { column :author, association: { label: :nickname }, sortable: true }
    assert_raises(ArgumentError) { titles(no_such_label, sort: "author:asc") }
  end
end
