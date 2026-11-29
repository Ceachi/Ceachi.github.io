# frozen_string_literal: true

# Build-time rules for the blog. A broken rule stops the build with a message that names the file and the fix.
# Runs locally (./dev.sh, tools/check_site.sh) and in .github/workflows/jekyll.yml.
#
# Every entry in the blog list (a post, or the first page of a blog in several parts):
#   1. exactly one category (the topic) from _data/blog_categories.yml
#   2. a short `excerpt` in the front matter (shown in the blog list), under MAX_EXCERPT characters
#   3. a `header.teaser` image that exists in /images/
#   9. `kind` (the format; default coffee-post) is an id from _data/kinds.yml, the fields that format lists under
#      `required` are filled in, and the topic is one of the format's `topics` (when it lists them)
# Posts (_posts/, _posts/ro/, _drafts/, _drafts/ro/):
#   4. `lang` matches the folder: ro in _posts/ro/ and _drafts/ro/ (set by _config.yml defaults), en elsewhere,
#      and `ref` links a post to its translation
#   5. every Romanian post has an English original with the same `ref`, and each `ref` is used by at most one
#      post per language (an English post without a Romanian version only warns)
#   6. `paper:` (optional) names an existing file in _publications/ (without .md)
# Blogs in several parts (_series/<blog>/, English only):
#   7. the folder has an index.md (the blog's first page, rules 1-3, plus a `date`), which the blog list shows
#   8. every part's file name starts with its number (01-, 02-, ...), which sets the order
#   The build also sets their addresses (/blog/<blog>/ and /blog/<blog>/<file name without NN->/) and gives each
#   page `series` (the folder name); index.md gets `series_overview: true` and `part_count`. The templates use them
#   (_includes/custom/series-*.html).
module BlogRules
  MAX_EXCERPT = 200
  LANGUAGES = %w[en ro].freeze

  module_function

  def fail!(doc, message)
    raise Jekyll::Errors::FatalException, "#{doc.relative_path}: #{message}"
  end

  # Rules 1-3.
  def check_listing(doc)
    site = doc.site
    allowed = (site.data["blog_categories"] || []).map { |c| c["name"] }
    categories = Array(doc.data["categories"])

    fail!(doc, "add a category, e.g. `categories: [#{allowed.first}]`. Allowed: #{allowed.join(', ')} " \
               "(edit _data/blog_categories.yml to add more).") if categories.empty?
    fail!(doc, "use exactly one category, found #{categories.inspect}. Use tags for anything else.") if categories.size > 1
    fail!(doc, "unknown category #{categories.first.inspect}. Allowed: #{allowed.join(', ')}.") unless allowed.include?(categories.first)

    # Jekyll fills `excerpt` from the first paragraph when it is missing; only a front-matter string counts.
    excerpt = doc.data["excerpt"]
    fail!(doc, "add a short description: `excerpt: One sentence about the post.`") unless excerpt.is_a?(String) && !excerpt.strip.empty?
    fail!(doc, "the excerpt has #{excerpt.strip.length} characters; keep it under #{MAX_EXCERPT}.") if excerpt.strip.length > MAX_EXCERPT

    teaser = doc.data.dig("header", "teaser").to_s.strip
    fail!(doc, "add an image: `header:` / `  teaser: posts/my-post/thumbnail.jpg` (path inside /images/).") if teaser.empty?
    fail!(doc, "the teaser image images/#{teaser} does not exist.") unless File.file?(File.join(site.source, "images", teaser))

    check_kind(doc)
  end

  # Rule 9.
  def check_kind(doc)
    kinds = doc.site.data["kinds"] || []
    kind = kinds.find { |k| k["id"] == doc.data["kind"].to_s }
    unless kind
      fail!(doc, "unknown kind #{doc.data['kind'].inspect}. Use one of: #{kinds.map { |k| k['id'] }.join(', ')} " \
                 "(edit _data/kinds.yml to add a format).")
    end
    Array(kind["required"]).each do |field|
      value = doc.data[field]
      next unless value.nil? || (value.respond_to?(:empty?) && value.empty?)

      fail!(doc, "a #{kind['label'].downcase} needs `#{field}:` in the front matter (see _data/kinds.yml and README.md).")
    end
    topic = Array(doc.data["categories"]).first
    return unless kind["topics"] && !Array(kind["topics"]).include?(topic)

    fail!(doc, "#{kind['name'].downcase} can be about #{Array(kind['topics']).join(', ')}, not #{topic.inspect} " \
               "(the format's `topics` in _data/kinds.yml).")
  end

  # Rules 1-3 and 6 (rules 4-5 run earlier, in check_translations).
  def check_post(post)
    check_listing(post)
    fail!(post, "add `ref: <slug>`; the English post and its Romanian translation share it.") if post.data["ref"].to_s.strip.empty?

    paper = post.data["paper"].to_s.strip
    # Same lookup as the templates (single.html, custom/list-row.html): _publications/<paper>.md
    unless paper.empty? || post.site.collections["publications"].docs.any? { |d| d.relative_path == "_publications/#{paper}.md" }
      fail!(post, "`paper: #{paper}` does not match a file in _publications/ (use the file name without .md).")
    end
  end

  # Rule 4 (runs first: the translation checks rely on it).
  def check_lang(post)
    lang = post.data["lang"].to_s
    fail!(post, "`lang` must be one of #{LANGUAGES.join(', ')} (got #{lang.inspect}).") unless LANGUAGES.include?(lang)
    folder_lang = post.relative_path.match?(%r!\A_(posts|drafts)/ro/!) ? "ro" : "en"
    return if lang == folder_lang

    fail!(post, "`lang: #{lang}` does not match the folder: Romanian posts go in _posts/ro/, English posts in _posts/. " \
                "Remove the `lang` line; the folder sets it.")
  end

  # Rules 4-5.
  def check_translations(site)
    site.posts.docs.each { |post| check_lang(post) }
    by_ref = site.posts.docs.group_by { |p| p.data["ref"].to_s }
    site.posts.docs.each do |post|
      ref = post.data["ref"].to_s
      next if ref.empty?
      langs = by_ref[ref].map { |p| p.data["lang"] }
      twin = by_ref[ref].find { |p| p != post && p.data["lang"] == post.data["lang"] }
      if twin
        fail!(post, "`ref: #{ref}` is also used by #{twin.relative_path} (same language). Each post needs its own " \
                    "`ref`; only a post and its translation share one.")
      end
      if post.data["lang"] == "ro" && !langs.include?("en")
        fail!(post, "no English post with `ref: #{ref}`. Romanian posts are translations of an English post.")
      elsif post.data["lang"] == "en" && !langs.include?("ro")
        Jekyll.logger.warn "Translation:", "#{post.relative_path} has no Romanian version yet (_posts/ro/, ref: #{ref})."
      end
    end
  end

  # Rules 7-8, and the data the templates use.
  def prepare_series(site)
    collection = site.collections["series"]
    return unless collection

    collection.docs.group_by { |d| d.relative_path.split("/")[1] }.each do |slug, docs|
      overview = docs.find { |d| File.basename(d.relative_path, ".*") == "index" }
      unless overview
        fail!(docs.first, "add _series/#{slug}/index.md, the first page of this blog " \
                          "(title, date, excerpt, categories, header.teaser; see README.md).")
      end
      fail!(overview, "add a `date:`; it places the blog in the blog list.") unless overview.data.key?("date")

      parts = docs - [overview]
      parts.each do |part|
        next if File.basename(part.relative_path).match?(/\A\d+-/)

        fail!(part, "start the file name with the part number, e.g. 01-#{File.basename(part.relative_path)} " \
                    "(the number sets the order).")
      end
      docs.each { |d| d.data["series"] = slug }
      overview.data["series_overview"] = true
      overview.data["part_count"] = parts.size
      overview.data["read_time"] = false   # the first page is a short introduction
      # Addresses without "index" and without the part number, so reordering the parts keeps their links:
      # /blog/<blog>/ and /blog/<blog>/<file name without NN->/
      overview.data["permalink"] ||= "/blog/#{slug}/"
      parts.each { |part| part.data["permalink"] ||= "/blog/#{slug}/#{File.basename(part.relative_path, '.*').sub(/\A\d+-/, '')}/" }
    end
  end
end

Jekyll::Hooks.register(:site, :post_read) do |site|
  BlogRules.check_translations(site)
  BlogRules.prepare_series(site)
end
Jekyll::Hooks.register(:posts, :pre_render) { |post| BlogRules.check_post(post) }
Jekyll::Hooks.register(:documents, :pre_render) do |doc|
  BlogRules.check_listing(doc) if doc.data["series_overview"]
end
