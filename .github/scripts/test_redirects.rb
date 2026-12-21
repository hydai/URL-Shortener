# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "redirects"
require_relative "check-targets"

class RedirectsTest < Minitest::Test
  URL = "https://example.com/slides?a=1&b=2"
  FIELDS = { "title" => "Talk", "description" => "投影片", "redirect_to" => URL }.freeze

  def source(fields)
    "#{YAML.dump(fields)}---\n"
  end

  def test_only_reads_front_matter
    assert_equal URL, Redirects.target(source(FIELDS) + "redirect_to: https://example.org/\n")
    misplaced = source(FIELDS.except("redirect_to")) + "redirect_to: #{URL}\n"
    assert_raises(ArgumentError) { Redirects.target(misplaced) }
    assert_raises(ArgumentError) { Redirects.target("redirect_to: #{URL}\n") }
    assert_raises(ArgumentError) { Redirects.target("---\ntitle: [\n---\n") }
  end

  def test_requires_nonempty_strings
    FIELDS.each_key do |key|
      [nil, "  ", 42].each do |invalid|
        assert_raises(ArgumentError) { Redirects.target(source(FIELDS.merge(key => invalid))) }
      end
    end
  end

  def test_url_format
    %w[http://example.com/ https://example.com:8443/ https://[::1]/].each do |url|
      assert_equal url, Redirects.normalize_url(url)
    end
    %w[/path ftp://example.com https:///path http://. https://bad..host https://example.com:99999].each do |url|
      assert_raises(ArgumentError, url) { Redirects.normalize_url(url) }
    end
  end

  def test_hyd_ai_slash_goes_before_query_and_fragment
    url = "https://hyd.ai/article?from=slides#intro"
    assert_equal "https://hyd.ai/article/?from=slides#intro", Redirects.normalize_url(url)
    assert_equal "https://hyd.ai/", Redirects.normalize_url("https://hyd.ai")
    assert_raises(ArgumentError) { Redirects.target(source(FIELDS.merge("redirect_to" => url))) }
  end

  def test_slug_rules_and_collisions
    assert_equal %w[COSCUP2024 new-1], Redirects.paths(%w[COSCUP2024.md new-1.markdown]).keys
    %w[New.md with--gap.md -start.md end-.md a_b.md bad.txt].each do |name|
      assert_raises(ArgumentError) { Redirects.paths([name]) }
    end
    assert_raises(ArgumentError) { Redirects.paths(%w[a.md a.markdown]) }
    assert_raises(ArgumentError) { Redirects.paths(%w[COSCUP2024.md coscup2024.md]) }
  end

  def test_legacy_paths_still_exist_with_original_case
    assert_equal Redirects::LEGACY.sort, Redirects.entries.keys.grep(/[A-Z]/).sort
  end

  def test_mismatched_output_and_published_template
    Dir.mktmpdir do |site|
      file = "#{site}/index.html"
      html = <<~HTML
        <noscript><meta http-equiv="refresh" content="0; url=#{CGI.escapeHTML(URL)}"></noscript>
        <a id="target" href="#{CGI.escapeHTML(URL)}"></a>
        <script>window.location.replace(document.getElementById("target").href);</script>
      HTML
      File.write(file, html)
      Redirects.check_page(file, URL)
      ["0; url=", 'id="target"', "window.location.replace"].each do |part|
        File.write(file, html.sub(part, ""))
        assert_raises(ArgumentError) { Redirects.check_page(file, URL) }
      end
      Dir.mkdir("#{site}/template")
      assert_raises(ArgumentError) { Redirects.check_site(site, {}) }
    end
  end
end

class TargetCheckTest < Minitest::Test
  def test_head_success_never_downloads_the_body
    check = lambda do |_url, head:|
      assert head
      204
    end
    TargetCheck.stub(:request, check) { assert_equal 204, TargetCheck.status("https://example.com/") }
  end

  def test_get_fallback_handles_success_http_failure_and_timeout
    [200, 404, 0].each do |response|
      methods = []
      check = lambda do |_url, head:|
        methods << (head ? :head : :get)
        head ? 405 : response
      end
      TargetCheck.stub(:request, check) { assert_equal response, TargetCheck.status("https://example.com/") }
      assert_equal %i[head get], methods
    end
  end
end
