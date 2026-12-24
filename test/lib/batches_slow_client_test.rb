require "test_helper"

# A CSV download keeps the cursor's transaction open while the client reads. A server that ends idle
# transactions (idle_in_transaction_session_timeout) must not end the export. Outside the test
# transaction, so the cursor's transaction is a real one.
class BatchesSlowClientTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  setup do
    skip "PostgreSQL only" unless Infotable::Sql.postgresql?(User.connection)
    @users = 3.times.map { |i| User.create!(name: "Slow #{i}", email: "slow#{i}@example.com") }
  end

  teardown do
    next unless @users

    User.connection.reconnect! # back to the server's settings, also after a killed session
    User.where(id: @users.map(&:id)).delete_all
  end

  test "a reader slower than idle_in_transaction_session_timeout still gets every batch" do
    User.connection.execute("SET idle_in_transaction_session_timeout = '300ms'")
    relation = User.where(id: @users.map(&:id)).order(:id)

    ids = []
    Infotable::Batches.each(relation, of: 2) do |batch|
      ids.concat(batch.map(&:id))
      sleep 0.6
    end

    assert_equal @users.map(&:id), ids
  end
end
