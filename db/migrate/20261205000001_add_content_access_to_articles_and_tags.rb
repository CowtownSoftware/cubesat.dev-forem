# cubesat.dev: who may read each article, and who may post with a tag. See FORK.md.
class AddContentAccessToArticlesAndTags < ActiveRecord::Migration[8.0]
  def change
    # 0 public, 1 members, 2 subscribers. Members is the default, so nothing becomes public by accident.
    add_column :articles, :access_level, :integer, default: 1, null: false
    # An admin's choice for one article. Null means follow the rules.
    add_column :articles, :access_override, :integer

    add_column :tags, :restricted, :boolean, default: false, null: false
    add_column :tags, :allowed_role_names, :string, array: true, default: [], null: false
  end
end
