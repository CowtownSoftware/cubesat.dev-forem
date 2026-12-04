# cubesat.dev: admin rules that set article access levels, and the site default. See FORK.md.
class CreateContentAccessRules < ActiveRecord::Migration[8.0]
  def change
    create_table :content_access_rules do |t|
      t.string :subject_type, null: false
      t.bigint :subject_id, null: false
      t.integer :access_level, null: false
      t.timestamps
    end
    add_index :content_access_rules, %i[subject_type subject_id], unique: true

    create_table :settings_content_accesses do |t|
      t.string :var, null: false
      t.text :value
      t.bigint :subforem_id
      t.timestamps
    end
    add_index :settings_content_accesses, %i[var subforem_id], unique: true
    add_index :settings_content_accesses, :subforem_id
  end
end
