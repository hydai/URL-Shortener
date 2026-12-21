# frozen_string_literal: true

require "fileutils"

# Serve the same HTML at both spellings, without adding a second redirect.
Jekyll::Hooks.register :site, :post_write do |site|
  site.collections.fetch("redirects").docs.each do |doc|
    slug = doc.basename_without_ext
    next if slug == slug.downcase

    original = doc.destination(site.dest)
    lowercase = site.in_dest_dir(slug.downcase, "index.html")
    next if File.identical?(original, lowercase) # Case-insensitive local filesystem.

    FileUtils.mkdir_p(File.dirname(lowercase))
    FileUtils.cp(original, lowercase)
  end
end
