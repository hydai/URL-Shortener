# frozen_string_literal: true

require "open3"
require_relative "redirects"

module TargetCheck
  module_function

  def request(url, head:)
    options = %w[--disable --globoff --silent --show-error --location --max-redirs 5
                 --proto =http,https --connect-timeout 5 --max-time 12]
    options << "--head" if head
    code, result = Open3.capture2("curl", *options, "--output", File::NULL,
                                  "--write-out", "%{http_code}", "--", url)
    result.success? ? code.to_i : 0
  end

  def status(url)
    # Some hosts reject HEAD even when a browser can load the URL.
    code = request(url, head: true)
    code.between?(200, 299) ? code : request(url, head: false)
  end
end

if $PROGRAM_NAME == __FILE__
  links = Redirects.entries
  failures = 0
  links.each do |slug, url|
    code = TargetCheck.status(url)
    if code.between?(200, 299)
      puts "/#{slug}/ HTTP #{code}"
    else
      reason = code.zero? ? "request failed" : "HTTP #{code}"
      warn "::error::/#{slug}/ target #{reason}"
      failures += 1
    end
  end
  puts "#{links.size - failures}/#{links.size} targets reachable."
  exit failures.zero?
end
