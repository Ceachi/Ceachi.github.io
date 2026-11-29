# frozen_string_literal: true

# Formats of blog entries (_data/kinds.yml): one page per format and, optionally, a header link.
#
#   - /blog/<slug>/ for every format: its description and only its entries, with the topic filter
#     (the same list as the blog page: _includes/custom/blog-list.html kind="<id>")
#   - `nav: true` adds the format's page to the header menu, right after Blog
#
# It also checks _data/kinds.yml (id, name, label and slug present and unique; no slug equal to a folder in
# _series/; `details: true` needs _includes/custom/kinds/<id>.html; `topics` must be names from
# _data/blog_categories.yml) and stops the build with a clear message if not.
module KindPages
  REQUIRED = %w[id name label slug].freeze

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      kinds = site.data["kinds"] || []
      check(site, kinds)
      kinds.each { |kind| site.pages << page_for(site, kind) }
      add_nav_links(site, kinds.select { |k| k["nav"] })
    end

    private

    def fail!(message)
      raise Jekyll::Errors::FatalException, "_data/kinds.yml: #{message}"
    end

    def check(site, kinds)
      kinds.each_with_index do |kind, i|
        missing = REQUIRED.reject { |key| kind[key].to_s.strip != "" }
        fail!("entry #{i + 1} needs #{missing.join(', ')}.") unless missing.empty?
        if kind["details"] && !File.file?(File.join(site.source, "_includes", "custom", "kinds", "#{kind['id']}.html"))
          fail!("`#{kind['id']}` has `details: true` but _includes/custom/kinds/#{kind['id']}.html does not exist.")
        end
      end
      known = (site.data["blog_categories"] || []).map { |c| c["name"] }
      kinds.each do |kind|
        unknown = Array(kind["topics"]) - known
        fail!("`#{kind['id']}` lists topics that are not in _data/blog_categories.yml: #{unknown.join(', ')}.") unless unknown.empty?
      end
      %w[id slug].each do |key|
        dupes = kinds.map { |k| k[key] }.tally.select { |_, n| n > 1 }.keys
        fail!("#{key} used more than once: #{dupes.join(', ')}.") unless dupes.empty?
      end
      series = (site.collections["series"]&.docs || []).map { |d| d.relative_path.split("/")[1] }.uniq
      clash = kinds.map { |k| k["slug"] } & series
      fail!("slug #{clash.join(', ')} is also a folder in _series/ (both would be /blog/#{clash.first}/).") unless clash.empty?
    end

    def page_for(site, kind)
      page = Jekyll::PageWithoutAFile.new(site, site.source, File.join("blog", kind["slug"]), "index.html")
      page.data.merge!(
        "layout" => "archive",
        "title" => kind["name"],
        "excerpt" => kind["description"],
        "author_profile" => true,
        "kind_page" => kind["id"]
      )
      page.content = %({% include custom/blog-list.html kind="#{kind['id']}" %}\n)
      page
    end

    def add_nav_links(site, kinds)
      return if kinds.empty?

      main = site.data.dig("navigation", "main") or return
      at = (main.index { |link| link["url"].to_s.chomp("/") == "/blog" } || main.size - 1) + 1
      links = kinds.map { |k| { "title" => k["name"], "url" => "/blog/#{k['slug']}/" } }
      links.reject! { |link| main.any? { |m| m["url"] == link["url"] } }
      main.insert(at, *links)
    end
  end
end
