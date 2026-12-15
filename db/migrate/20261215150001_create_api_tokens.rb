class CreateApiTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :api_tokens do |t|
      t.references :user, null: false, type: :integer, foreign_key: { on_delete: :cascade }
      # Set only for tokens limited to one event group, such as a raw-times gateway token (#2252).
      t.references :event_group, type: :integer, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :token_digest, null: false
      t.string :scopes, array: true, null: false, default: ["read"]
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at
      t.timestamps
    end

    add_index :api_tokens, :token_digest, unique: true
  end
end
