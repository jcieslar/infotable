class AddBalanceToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :balance, :decimal, precision: 8, scale: 2 # PostgreSQL refuses 10^6 and more
  end
end
