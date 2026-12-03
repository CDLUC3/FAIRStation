module Imports
  class DoiExtractor
    # Find a DOI at a word boundary, including after a label or resolver URL.
    # It starts with "10." and a numeric registrant code that may contain dots,
    # then a slash and a nonempty suffix that extends to the next whitespace.
    PATTERN = /\b10\.\d+(?:\.\d+)*\/\S+/

    def self.extract(value)
      value.to_s[PATTERN]&.downcase&.unicode_normalize
    end
  end
end
