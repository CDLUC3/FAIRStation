class AddConferencePaperOutputKind < ActiveRecord::Migration[8.1]
  PREVIOUS_KINDS = %w[
    article audio_visual book book_chapter dataset dissertation event image interactive_resource
    other output_management_plan peer_review physical_object preprint report software sound standard
  ].freeze

  def up
    replace_kind_constraint(PREVIOUS_KINDS + [ "conference_paper" ])
  end

  def down
    execute "UPDATE outputs SET kind = 'other' WHERE kind = 'conference_paper'"
    replace_kind_constraint(PREVIOUS_KINDS)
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
