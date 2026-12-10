# cubesat.dev: who may read each article, and who may post with a tag. See FORK.md.
class AddContentAccessToArticlesAndTags < ActiveRecord::Migration[8.0]
  def change
    # strong_migrations can't look inside change_table, so it stops this migration.
    # It is safe: on Postgres 11+ adding columns with constant defaults is instant
    # and rewrites no rows.
    safety_assured do
      change_table :articles, bulk: true do |t|
        # 0 public, 1 members, 2 subscribers. Members is the default, so nothing becomes public by accident.
        t.integer :access_level, default: 1, null: false
        # An admin's choice for one article. Null means follow the rules.
        t.integer :access_override
      end

      change_table :tags, bulk: true do |t|
        t.boolean :restricted, default: false, null: false
        t.string :allowed_role_names, array: true, default: [], null: false
      end
    end
  end
end
