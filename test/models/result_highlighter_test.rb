# encoding: UTF-8

require File.join(File.expand_path(File.dirname(__FILE__)), '../test_helper')

class ResultHighlighterTest < ActiveSupport::TestCase

  def result(origin, score, *positions, type: 'prefLabel')
    {
      'uri' => "http://sns.uba.de/umthes/de/#{origin}", 'score' => score, 'pref_label' => origin.capitalize,
      'positions' => positions.map { |from, to, source|
        { 'char_start' => from, 'char_end' => to, 'matched_text' => 'x', 'matched_label_type' => type, 'source' => source || 'content' }
      }
    }
  end

  def html(text, results, **opts)
    ResultHighlighter.new(text, results, source: 'content', **opts).to_html
  end

  test 'marks a match and escapes the surrounding text' do
    out = html('Ärger <b>mit</b> dem Mond', [result('mond', 0.9, [21, 25])])

    assert_includes out, 'Ärger &lt;b&gt;mit&lt;/b&gt; dem '
    assert_match(/data-origins="mond"[^>]*>Mond<\/mark>/, out)
  end

  test 'offsets count characters, not bytes' do
    out = html('Größe 😀 Mond', [result('mond', 0.5, [8, 12])])

    assert_match(/>Mond<\/mark>/, out)
  end

  test 'overlapping matches are cut at boundaries and carry all concepts' do
    out = html('Weltraumfahrt', [result('weltraum', 0.9, [0, 8]), result('raumfahrt', 0.2, [4, 13])])

    assert_equal 3, out.scan('<mark').size
    assert_match(/data-origins="weltraum raumfahrt"[^>]*>raum<\/mark>/, out)
    assert_match(/data-origins="raumfahrt"[^>]*>fahrt<\/mark>/, out)
  end

  test 'colours by label type' do
    types = { 'prefLabel' => 'pref', 'altLabel' => 'alt', 'hiddenLabel' => 'hidden', 'usedForCombination' => 'combination' }
    types.each do |label_type, css|
      assert_includes html('Mond', [result('mond', 0.9, [0, 4], type: label_type)]), %(class="hl hl-#{css}")
    end
    assert_includes html('Mond', [result('mond', 0.9, [0, 4], type: 'nonsense')]), 'hl-other'
  end

  test 'on overlap the higher ranking label type decides the colour' do
    out = html('Weltraum', [result('a', 0.9, [0, 8], type: 'hiddenLabel'), result('b', 0.1, [0, 8], type: 'prefLabel')])

    assert_includes out, 'hl-pref'
  end

  test 'lists the label types of a mark' do
    out = html('Weltraum', [result('a', 0.9, [0, 8], type: 'hiddenLabel'), result('b', 0.1, [0, 8], type: 'prefLabel')])

    assert_includes out, 'data-types="hidden pref"'
  end

  test 'only the requested source is marked' do
    out = html('Mond', [result('mond', 0.9, [0, 4, 'title'])])

    assert_not_includes out, '<mark'
  end

  test 'restricts to the given origins' do
    results = [result('mond', 0.9, [0, 4]), result('sonne', 0.9, [5, 10])]
    out = html('Mond Sonne', results, origins: ['sonne'])

    assert_equal 1, out.scan('<mark').size
    assert_match(/>Sonne<\/mark>/, out)
  end

  test 'ignores invalid positions' do
    out = html('Mond', [result('mond', 0.9, [3, 3], [10, 12])])

    assert_not_includes out, '<mark'
  end
end
