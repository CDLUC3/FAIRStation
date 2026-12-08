module Matching
  class LiteralPhraseMatcher
    # Match the first literal phrase, ignoring case. Letters and digits cannot
    # touch either end, but spaces, punctuation, and string boundaries can.
    def match(text, phrase)
      text.match(pattern(phrase))
    end

    def pattern(phrase)
      /(?<![[:alnum:]])#{Regexp.escape(phrase)}(?![[:alnum:]])/i
    end
  end
end
