require "test_helper"

class BatchesTest < ActiveSupport::TestCase
  setup do
    author = Author.create!(name: "A")
    7.times { |i| Post.create!(author: author, title: "Post #{i}", views_count: (i * 3) % 5) }
  end

  # Batches, stopping after 10 so a reader that never ends fails instead of hanging
  def batches(relation, of: 3)
    result = []
    Infotable::Batches.each(relation, of: of) do |batch|
      result << batch
      break if result.size > 10
    end
    result
  end

  test "yields every record once, in the relation's order, at most `of` per batch" do
    relation = Post.order(views_count: :desc, id: :asc)
    result = batches(relation)

    assert_equal [ 3, 3, 1 ], result.map(&:size)
    assert_equal relation.pluck(:id), result.flatten.map(&:id)
  end

  test "an exact multiple of the batch size ends without an empty batch" do
    ids = Post.order(:id).limit(6).pluck(:id)
    assert_equal [ 3, 3 ], batches(Post.where(id: ids).order(:id)).map(&:size)
  end

  test "nothing to read yields nothing" do
    assert_empty batches(Post.none)
    assert_empty batches(Post.where(title: "nope"))
  end

  test "records are typed and complete like a normal load" do
    loaded = batches(Post.order(:id)).flatten.first
    expected = Post.order(:id).first

    assert_kind_of Time, loaded.created_at
    assert_equal expected.attributes, loaded.attributes
  end

  test "preloads the relation's associations" do
    assert batches(Post.order(:id).preload(:author)).flatten.all? { _1.association(:author).loaded? }
    assert batches(Post.order(:id).includes(:comments)).flatten.all? { _1.association(:comments).loaded? }
  end

  test "keeps extra selected columns of grouped relations" do
    relation = Author.joins(:posts).group("authors.id").select("authors.*, COUNT(posts.id) AS posts_n").order("posts_n DESC")
    assert_equal 7, batches(relation).flatten.first.posts_n
  end

  test "eager_load relations still come in order with their association" do
    result = batches(Post.eager_load(:author).order(:id)).flatten

    assert_equal Post.order(:id).pluck(:id), result.map(&:id)
    assert result.all? { _1.association(:author).loaded? }
  end

  test "the query cache does not answer later batches with the first one" do
    ActiveRecord::Base.cache do
      assert_equal Post.order(:id).pluck(:id), batches(Post.order(:id), of: 2).flatten.map(&:id)
    end
  end
end
