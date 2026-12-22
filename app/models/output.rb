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
    normalized = normalized_title(title)
    normalized.present? && normalized == normalized_title(other_title)
  end

  private

  def normalized_title(value)
    # Ignore bibliographic formatting only when comparing an existing DOI claim.
    # Indexes sometimes split a formula (CO 2) or a parenthesized name (O donata).
    value.to_s.unicode_normalize.gsub(%r{</?i>}i, "").tr("’‐‑", "'-")
      .tr("₀₁₂₃₄₅₆₇₈₉", "0123456789").squish
      .gsub(/(?<=[A-Z]{2}) (?=\d\b)/, "").gsub(/(\([A-Z]) (?=[a-z]+\))/, '\1')
      .downcase.gsub(/ ([),.:])/, '\1').gsub("( ", "(")
  end
end
