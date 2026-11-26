require 'erb'

# Marks the matches reported by the autoclassify service (`positions` of each
# result in api_response_body) in the text they were found in.
#
# Offsets refer to the text the service received, one field at a time
# (`source`: "title" or "content"). Overlapping matches of different concepts
# are not nested: the text is cut at every match boundary and each piece is
# marked with all concepts covering it.
class ResultHighlighter
  Span = Struct.new(:from, :to, :origin, :label, :score, :type, keyword_init: true)

  # Label types of the service (`matched_label_type`) by CSS key, ordered by
  # priority: where matches of different types overlap, the first one wins.
  LABEL_TYPES = {
    'prefLabel' => 'pref',
    'altLabel' => 'alt',
    'hiddenLabel' => 'hidden',
    'usedForCombination' => 'combination'
  }.freeze

  # @param text [String] the field the offsets refer to
  # @param results [Array<Hash>] `results` of the service response
  # @param source [String] "title" or "content"
  # @param origins [Array<String>, nil] only highlight these concepts (by origin)
  def initialize(text, results, source:, origins: nil)
    @text = text.to_s
    @source = source.to_s
    @origins = origins&.to_set
    @spans = build_spans(Array(results))
  end

  def any?
    @spans.any?
  end

  # HTML-escaped text with <mark> elements around the matches
  def to_html
    return ERB::Util.html_escape(@text) if @spans.empty?

    bounds = ([0, @text.length] + @spans.flat_map { |s| [s.from, s.to] }).uniq.sort
    html = +''
    bounds.each_cons(2) do |from, to|
      piece = @text[from...to]
      active = @spans.select { |s| s.from <= from && s.to >= to }
      html << (active.empty? ? ERB::Util.html_escape(piece) : mark(piece, active))
    end
    html.html_safe
  end

  def self.concept_origin(uri)
    uri.to_s.split('/').last
  end

  private

  def build_spans(results)
    results.flat_map do |result|
      origin = self.class.concept_origin(result['uri'])
      next [] if origin.blank? || (@origins && !@origins.include?(origin))

      Array(result['positions']).filter_map do |pos|
        next unless pos['source'].to_s == @source

        from = pos['char_start'].to_i
        to = [pos['char_end'].to_i, @text.length].min
        next unless from >= 0 && from < to

        Span.new(from: from, to: to, origin: origin,
                 label: result['pref_label'], score: result['score'].to_f,
                 type: pos['matched_label_type'].to_s)
      end
    end
  end

  def mark(piece, active)
    origins = active.map(&:origin).uniq
    type = LABEL_TYPES.find { |name, _| active.any? { |s| s.type == name } }&.last || 'other'
    types = active.map { |s| LABEL_TYPES[s.type] || 'other' }.uniq
    tooltip = active.uniq { |s| [s.origin, s.type] }.map { |s| tooltip_line(s) }.join("
")

    %(<mark class="hl hl-#{type}" data-origins="#{ERB::Util.html_escape(origins.join(' '))}" data-types="#{types.join(' ')}" title="#{ERB::Util.html_escape(tooltip)}">#{ERB::Util.html_escape(piece)}</mark>)
  end

  def tooltip_line(span)
    type = I18n.t(span.type, scope: 'txt.views.document.show.label_types', default: span.type)
    "#{span.label} (#{format('%.4f', span.score)}) · #{type}"
  end
end
