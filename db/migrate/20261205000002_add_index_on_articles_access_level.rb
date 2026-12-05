class AddIndexOnArticlesAccessLevel < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    add_index :articles, :access_level, algorithm: :concurrently
  end
end
