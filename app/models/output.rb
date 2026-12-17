class Output < ApplicationRecord
  # Normalized work types from DMP Tool Works Matching and DataCite.
  KINDS = %w[
    article audio_visual book book_chapter conference_paper dataset dissertation event image
    interactive_resource other output_management_plan peer_review physical_object preprint report software sound standard
  ].freeze

  has_many :source_identifiers, as: :record, dependent: :destroy, inverse_of: :record
  has_many :candidate_matches, dependent: :destroy
  has_many :research_activities, -> { distinct }, through: :candidate_matches

  normalizes :doi, with: ->(value) { value.strip.downcase.sub(%r{\Ahttps?://(?:dx\.)?doi\.org/}, "").strip.presence }
  normalizes :kind, with: ->(value) { value.strip.downcase }

  validates :kind, inclusion: { in: KINDS }
  validates :doi, uniqueness: true, allow_nil: true

  def same_title?(other_title)
    title.present? && normalized_title(title) == normalized_title(other_title)
  end

  private

  def normalized_title(value)
    value.to_s.squish.downcase.unicode_normalize
  end
end
