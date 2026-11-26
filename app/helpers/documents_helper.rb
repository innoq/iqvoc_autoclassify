module DocumentsHelper
  # The service's result (score, score_trace, positions) for a concept, from the
  # response stored with the document. nil for documents without one.
  def autoclassify_result(document, origin)
    return unless document.is_a?(Document::Autoclassify2::Plain)

    body = document.api_response_body
    return unless body.is_a?(Hash)

    Array(body['results']).find { |r| ResultHighlighter.concept_origin(r['uri']) == origin }
  end

  # What a signal of the score trace saw, in words
  def score_signal_description(trace)
    scope = 'txt.views.document.show.score_details.descriptions'
    case trace['signal']
    when 'label_type'
      t('label_type', scope: scope,
        type: t(trace['matched_label_type'].to_s, scope: 'txt.views.document.show.label_types', default: trace['matched_label_type'].to_s))
    when 'specificity'
      t('specificity', scope: scope, count: trace['token_length'].to_i)
    when 'frequency'
      t('frequency', scope: scope, count: trace['match_count'].to_i, total: trace['total_tokens'].to_i)
    when 'title'
      t('title', scope: scope)
    when 'named_entity'
      t('named_entity', scope: scope, type: trace['entity_type'].to_s, text: trace['entity_text'].to_s)
    else
      ''
    end
  end

  def score_signal_name(trace)
    t(trace['signal'], scope: 'txt.views.document.show.score_details.signals', default: trace['signal'].to_s)
  end

  # Legend of the match colours: the label types occurring in the document
  def highlight_legend(document)
    return unless document.is_a?(Document::Autoclassify2::Plain)

    body = document.api_response_body
    return unless body.is_a?(Hash)

    present = Array(body['results']).flat_map { |r| Array(r['positions']) }.map { |p| p['matched_label_type'] }.uniq
    types = ResultHighlighter::LABEL_TYPES.select { |name, _| present.include?(name) }
    return if types.empty?

    content_tag(:div, class: 'hl-legend mb-2') do
      safe_join(types.map { |name, key|
        content_tag(:label, class: 'form-check form-switch form-check-inline', data: { type: key }) do
          tag.input(type: 'checkbox', role: 'switch', checked: true, class: 'form-check-input') +
            content_tag(:mark, t(name, scope: 'txt.views.document.show.label_types'), class: "hl hl-#{key}")
        end
      })
    end
  end

  # Text of a document field ("title" or "content") with the matches of the
  # autoclassify service marked. Falls back to the plain (escaped) text for
  # documents without positions, e.g. classic ones.
  def highlighted_document_text(document, source)
    text = document.public_send(source)
    return text unless document.is_a?(Document::Autoclassify2::Plain)

    body = document.api_response_body
    return text unless body.is_a?(Hash)

    origins = document.classifications.filter_map { |c| c.concept&.origin }
    ResultHighlighter.new(text, body['results'], source: source, origins: origins).to_html
  end

  def classification_augmentation(document, classifications, classification) # XXX: bad API
    return augmented_classifications(document, classifications)[classification.id]
  end

  # XXX: all this is probably _way_ more complex than it needs to be
  def augmented_classifications(document, classifications) # XXX: rename (misleading; only returns details)
    return @augmented_classifications if @augmented_classifications
    trace = get_trace(document)

    # invert concept index; list of label IDs by concept ID
    index = trace['concept_index'].each_with_object({}) { |data, hsh|
      label_id, concept_ids = data
      concept_ids.each { |id|
        hsh[id] ||= []
        hsh[id] << label_id.to_i # trace's integer keys are actually strings (due to JSON)
      }
    }

    # list of labelings by concept ID
    labelings = Labeling::Base.where(owner_id: index.keys). # XXX: database queries don't belong into helpers!?
        select([:type, :owner_id, :target_id])
    labelings = labelings.each_with_object({}) { |ln, hsh|
      hsh[ln.owner_id] ||= []
      hsh[ln.owner_id] << ln
    }
    # FIXME: inefficient; duplicates `augmented_fulltext` functionality
    label_ids = (trace['label_index']).values.flatten
    label_ids+= (trace['result_index']).values.flatten
    labels = Iqvoc::Xllabel.base_class.# XXX: database queries don't belong into helpers!?
        where(id: label_ids.uniq, language: I18n.locale).
        select([:id, :origin, :value, :language])
    # labels by ID
    labels = labels.each_with_object({}) { |label, hsh| hsh[label.id] = label }

    # list of labels by concept ID by labeling type
    label_index = classifications.each_with_object({}) { |classification, hsh|
      concept_id = classification.concept.id
      hsh[concept_id] = labelings[concept_id].each_with_object({}) { |ln, obj|
        # list of label IDs by labeling type
        if index[concept_id].include?(ln.target_id) # NB: relevant labels only
          obj[ln.type] ||= []
          obj[ln.type] << labels[ln.target_id]
        end
      }
    }

    return @augmented_classifications = classifications.each_with_object({}) { |classification, hsh|
      hsh[classification.id] = content_tag(:div, {class: 'details'}) do
        label_index[classification.concept.id].map { |type, labels|
          caption = type.constantize.model_name.human(count: 2)
          render_ulist(caption, labels) do |label|
            uri = label_path(id: label.origin)
            link_to(label.to_s, uri)
          end
        }.join("\n").html_safe
      end
    }
  end

  def augmented_fulltext(document)
    trace = get_trace(document)
    label_ids = trace.map { |_, v| v.values }.flatten.uniq

    labels = Iqvoc::Xllabel.base_class.# XXX: database queries don't belong into helpers!!
    where(id: label_ids).
        select([:id, :origin, :value, :language])
    # labels by ID
    labels = labels.each_with_object({}) { |label, hsh| hsh[label.id] = label }

    return trace['result_index'].map { |sentence_key, _|

      # ROW: Original Sentence (more or less original)
      segment = [%Q(<blockquote>#{h sentence_key}</blockquote>)]

      # ROW: All given regular labels
      if trace.key?('label_index') && !trace['label_index'][sentence_key].empty?
        segment << "<strong>Labels (1)</strong>:"
        segment << trace['label_index'][sentence_key].map { |label_id|
          label = labels[label_id]

          if label
            classes = ['hint']
            details = [
                "<h3>#{label.class.model_name.human(count: 1)}</h3>",
                link_to(label.to_s, label_path(id: label.origin))
            ]

            %Q(<span class="#{classes.join ' '}">#{h label}</span>) +
                %Q(<div class="details">#{details.join("\n")}</div>)
          end
        }.compact.join(', ')
        segment << "\n\n"
      end

      # ROW: All resulting labels
      if trace.key?('result_index') && !trace['result_index'][sentence_key].empty?
        segment << "<strong>Labels (2)</strong>:"
        segment << trace['result_index'][sentence_key].map { |label_id|
          label = labels[label_id]
          #pp "LABEL: #{label_id} -> #{label}"

          if label
            classes = ['hint']
            details = [
                "<h3>#{label.class.model_name.human(count: 1)}</h3>",
                link_to(label.to_s, label_path(id: label.origin))
            ]

            if trace['phrase_index'][sentence_key].include? label_id
              classes << 'compounds'
              caption = "#{CompoundForm::Base.model_name.human(count: 1)} (Phrase)"
              compound_labels = CompoundForm::Base.where(domain_id: label_id).first().compound_form_contents.map {|cfc| cfc.label } # XXX: database queries don't belong into helpers!!
              details << render_olist(caption, compound_labels.uniq) do |id| # TODO: i18n
                uri = label_path(id: id.origin)
                link_to(id.value, uri)
              end
            end

            if trace['compound_index'][sentence_key].include? label_id
              classes << 'compounds'
              caption = "#{CompoundForm::Base.model_name.human(count: 1)}"
              compound_labels = CompoundForm::Base.where(domain_id: label_id).first().compound_form_contents.map {|cfc| cfc.label } # XXX: database queries don't belong into helpers!!
              details << render_olist(caption, compound_labels.uniq) do |id| # TODO: i18n
                uri = label_path(id: id.origin)
                link_to(id.value, uri)
              end
            end

            if trace['homograph_index'][sentence_key].include? label_id
              classes << 'compounds'
              caption = '(Homograph)'
              details << caption
            end

            concepts = trace['concept_index'][label_id.to_s]
            if concepts
              concepts = Iqvoc::Concept.base_class.where(id: concepts) # XXX: database queries don't belong into helpers!?
              concepts = concepts.index_by(&:id)
              classes << 'concepts'
              caption = Iqvoc::Concept.base_class.model_name.human(count: 2)
              details << render_ulist(caption, concepts) do |id, concept|
                uri = concept_path(id: concept.origin)
                link_to(concept.to_s, uri) # XXX: `to_s` is expensive (label loaded lazily)
              end
            end

            %Q(<span class="#{classes.join ' '}">#{h label}</span>) +
                %Q(<div class="details">#{details.join("\n")}</div>)
          end
        }.compact.join(', ')
        segment << "\n\n"
      end

      # ROW: All unused tokens
      # if trace.key?('token_index') && !trace['token_index'][sentence_key].empty?
      #   segment << "Ohne Label:"
      #   segment << trace['token_index'][sentence_key].map { |word|
      #     classes = ['hint']
      #
      #     %Q(<span class="#{classes.join ' '}">#{h word}</span>)+
      #         %Q(<div class="details">kein Label gefunden</div>)
      #   }.compact
      #   segment << "\n\n"
      # end

      content_tag(:div, segment.reject(&:empty?).join(' ').html_safe, {class: 'sentence'})
    }.join("\n")
  end

  def render_ulist(caption, items, &block)
    caption = "<h4>#{h caption}</h4>"
    list = content_tag :ul do
      items.map { |item|
        content_tag :li, yield(item)
      }.join("\n").html_safe
    end
    return caption + list
  end

  def render_olist(caption, items, &block)
    caption = "<h4>#{h caption}</h4>"
    list = content_tag :ol do
      items.map { |item|
        content_tag :li, yield(item)
      }.join("\n").html_safe
    end
    return caption + list
  end

  def get_trace(document) # NB: integer keys are actually strings (due to JSON)
    # NB: `@trace` already used in template
    return @tracedata ||= JSON.parse(document.classification_trace.trace)
  end

end
