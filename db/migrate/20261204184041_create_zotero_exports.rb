class CreateZoteroExports < ActiveRecord::Migration[8.1]
  def change
    create_table :zotero_exports do |t|
      t.references :candidate_match, null: false, foreign_key: true, index: { unique: true }
      t.string :group_id, :last_error
      t.string :item_key, limit: 8, null: false
      t.string :token, null: false, index: { unique: true }
      t.string :status, null: false, default: "pending"
      t.timestamps
    end
  end
end
