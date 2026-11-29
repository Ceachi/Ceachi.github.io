---
permalink: /
author_profile: true
redirect_from:
  - /about/
  - /about.html
---

{% comment %} Home page: the latest posts, then the newest papers. The sidebar (profile, about text) is on every page. {% endcomment %}

{% include custom/blog-items.html %}
<section class="home-section">
  <h2><a href="{{ '/blog/' | relative_url }}">Latest Posts</a></h2>
  {% if blog_items.size > 0 %}
  <ul class="row-list">
    {% for row_post in blog_items limit: 3 %}
      {% include custom/list-row.html item=row_post compact=true %}
    {% endfor %}
  </ul>
  <p class="section-more"><a href="{{ '/blog/' | relative_url }}">All posts →</a></p>
  {% else %}
  <p class="section-empty">First posts coming soon.</p>
  {% endif %}
</section>

{% assign pubs = site.publications | sort: "date" | reverse %}
{% if pubs.size > 0 %}
<section class="home-section">
  <h2><a href="{{ '/publications/' | relative_url }}">My Academic Papers</a></h2>
  <ul class="row-list">
    {% for pub in pubs limit: 3 %}
      {% include custom/list-row.html item=pub compact=true %}
    {% endfor %}
  </ul>
  <p class="section-more"><a href="{{ '/publications/' | relative_url }}">All {{ pubs.size }} papers →</a></p>
</section>
{% endif %}
