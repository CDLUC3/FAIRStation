class ExpandOutputWorkTypes < ActiveRecord::Migration[8.1]
  WORK_TYPES = %w[
    article audio_visual book book_chapter dataset dissertation event image interactive_resource
    other output_management_plan peer_review physical_object preprint report software sound standard
  ].freeze

  def up
    replace_kind_constraint(WORK_TYPES + [ "paper" ])
    execute "UPDATE outputs SET kind = 'article' WHERE kind = 'paper'"
    replace_kind_constraint(WORK_TYPES)
  end

  def down
    replace_kind_constraint(%w[article dataset paper])
    execute "UPDATE outputs SET kind = 'paper' WHERE kind = 'article'"
    replace_kind_constraint(%w[paper dataset])
  end

  private

  def replace_kind_constraint(kinds)
    allowed = kinds.map { |kind| connection.quote(kind) }.join(", ")
    execute <<~SQL
      ALTER TABLE outputs DROP CHECK outputs_kind,
        ADD CONSTRAINT outputs_kind CHECK (kind IN (#{allowed}))
    SQL
  end
end
