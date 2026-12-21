# frozen_string_literal: true

require "cgi"
require "uri"
require "yaml"

module Redirects
  # These published paths predate the lowercase rule. Do not rename them.
  LEGACY = (%w[CNTUGOSSIntern COSCUP2020SOLL COSCUP2020Startups COSCUP2024
               HeadFirstEOFv1 SoliditySummit2020] +
            (1..30).map { |n| "HeadFirstEOFv1-Lecture-#{n}" }).freeze
  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  HOST_LABEL = /\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/i

  module_function

  def normalize_url(url)
    uri = URI.parse(url)
    host = uri.hostname
    valid_host = host && !host.empty? &&
                 (host.include?(":") || host.split(".", -1).all? { |label| HOST_LABEL.match?(label) })
    unless uri.is_a?(URI::HTTP) && valid_host && uri.port.between?(1, 65_535)
      raise ArgumentError, "expected an absolute HTTP(S) URL with a valid host"
    end

    return url unless host.casecmp?("hyd.ai") && !uri.path.end_with?("/")

    uri.path += "/"
    uri.to_s
  rescue URI::Error
    raise ArgumentError, "invalid HTTP(S) URL"
  end

  def target(source)
    header = source[/\A---[ \t]*\r?\n(.*?)^(?:---|\.\.\.)[ \t]*\r?$/m, 1]
    raise ArgumentError, "missing YAML front matter" unless header

    data = YAML.safe_load(header)
    raise ArgumentError, "front matter must be a mapping" unless data.is_a?(Hash)

    %w[title description redirect_to].each do |key|
      value = data[key]
      raise ArgumentError, "missing or empty #{key}" unless value.is_a?(String) && value.match?(/\S/)
    end

    url = data.fetch("redirect_to")
    raise ArgumentError, "hyd.ai paths need a trailing slash" unless normalize_url(url) == url

    url
  rescue Psych::Exception => e
    raise ArgumentError, "invalid YAML: #{e.message}"
  end

  def paths(files)
    seen = {}
    files.to_h do |file|
      slug = File.basename(file, ".*")
      unless %w[.md .markdown].include?(File.extname(file)) && (SLUG.match?(slug) || LEGACY.include?(slug))
        raise ArgumentError, "#{file}: invalid filename, use lowercase letters, digits and single hyphens"
      end
      if (other = seen[slug.downcase])
        raise ArgumentError, "#{file}: slug conflicts with #{other}"
      end

      seen[slug.downcase] = file
      [slug, file]
    end
  end

  def entries
    files = paths(Dir["_redirects/*"])
    raise ArgumentError, "missing _redirects/template.md" unless files.delete("template") == "_redirects/template.md"

    files.transform_values do |file|
      target(File.read(file))
    rescue ArgumentError => e
      raise ArgumentError, "#{file}: #{e.message}"
    end
  end

  def check_page(file, url)
    html = File.read(file)
    href = html[/<a id="target" href="([^"]*)"/, 1]
    refresh = html[%r{<noscript>\s*<meta http-equiv="refresh" content="0; url=([^"]*)">}i, 1]
    unless [href, refresh].all? { |value| value && CGI.unescapeHTML(value) == url } &&
           html.include?('window.location.replace(document.getElementById("target").href)')
      raise ArgumentError, "#{file}: link, script or fallback does not match redirect_to"
    end
  end

  def check_site(site, links)
    raise ArgumentError, "template published" if File.exist?("#{site}/template")

    links.each do |slug, url|
      original = "#{site}/#{slug}/index.html"
      check_page(original, url)
      next if slug == slug.downcase

      lowercase = "#{site}/#{slug.downcase}/index.html"
      raise ArgumentError, "#{lowercase}: incorrect alias" unless File.binread(lowercase) == File.binread(original)
    end
    check_page("#{site}/index.html", target(File.read("index.md")))
    error_page = File.read("#{site}/404.html")
    if error_page.match?(/<script|http-equiv=["']refresh/i) || !error_page.include?('href="https://hyd.ai/"')
      raise ArgumentError, "404 must offer a blog link without redirecting"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    abort "Usage: validate-redirects.sh [--built]" unless ARGV.empty? || ARGV == ["--built"]
    links = Redirects.entries
    Redirects.check_site("_site", links) if ARGV.include?("--built")
    puts "Validated #{links.size} redirects#{' and built pages' unless ARGV.empty?}."
  rescue ArgumentError, SystemCallError => e
    abort "Error: #{e.message}"
  end
end
