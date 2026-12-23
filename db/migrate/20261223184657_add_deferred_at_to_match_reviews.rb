class AddDeferredAtToMatchReviews < ActiveRecord::Migration[8.1]
  def up
    add_column :match_reviews, :deferred_at, :datetime
    add_check_constraint :match_reviews, "deferred_at IS NULL OR (event IN ('confirmed', 'dismissed') AND queue_position IS NULL)",
      name: "match_reviews_deferral"
  end

  def down
    if select_value("SELECT 1 FROM match_reviews WHERE deferred_at IS NOT NULL LIMIT 1")
      raise ActiveRecord::IrreversibleMigration, "Review deferral times would be lost"
    end

    remove_check_constraint :match_reviews, name: "match_reviews_deferral"
    remove_column :match_reviews, :deferred_at
  end
end
