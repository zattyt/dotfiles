#!/usr/bin/env python3
"""Build the local Ares homepage and its Firefox bookmark policy from one source."""
import argparse
import html
import json
from pathlib import Path
import shutil
from urllib.parse import urlparse, urlunparse

ROOT = Path(__file__).resolve().parent
ESC = html.escape


def validate_url(url):
    parsed = urlparse(url)
    if parsed.scheme != "https" or not parsed.netloc or parsed.username or parsed.password:
        raise ValueError(f"Expected an HTTPS public resource URL: {url}")
    return urlunparse(parsed._replace(path=parsed.path or "/"))


def build(output, wallpaper=None, emblem=None):
    source = json.loads((ROOT / "resources.json").read_text())
    page = (ROOT / "home.template.html").read_text()
    tabs, sections, bookmarks = [], [], []
    for group in source["groups"]:
        name, slug = group["name"], group["id"]
        tabs.append(f'<button type="button" class="tab" data-filter="{ESC(slug)}" aria-pressed="false">{ESC(name)}</button>')
        entries = []
        for link in group["links"]:
            url = validate_url(link["url"])
            entries.append(
                f'<li class="resource"><a href="{ESC(url)}"><span class="resource-info">'
                f'<strong>{ESC(link["name"])}</strong><small>{ESC(link["description"])}</small>'
                '</span><span class="arrow" aria-hidden="true">↗</span></a></li>'
            )
            bookmarks.append({"Title": link["name"], "URL": url, "Placement": "menu", "Folder": name})
        sections.append(
            f'<section class="category" data-category="{ESC(slug)}" data-name="{ESC(name)}">'
            f'<header class="category-header"><h2>{ESC(name)}</h2><span class="section-count">{len(entries)}</span></header>'
            '<ul class="resource-list">' + "\n".join(entries) + '</ul></section>'
        )
    # Blank titles make the toolbar icon-only. Firefox identifies policy
    # bookmarks by URL, so a toolbar URL must not also be emitted for the menu.
    # Favicons are populated by Firefox when the sites are visited.
    toolbar = []
    for item in source["toolbar"]:
        url = validate_url(item["url"])
        toolbar.append({"Title": "", "URL": url, "Placement": "toolbar"})
    toolbar_urls = {entry["URL"] for entry in toolbar}
    bookmarks = [entry for entry in bookmarks if entry["URL"] not in toolbar_urls]
    page = page.replace("<!-- ARES_TABS -->", "\n".join(tabs)).replace("<!-- ARES_LINKS -->", "\n".join(sections))
    output.mkdir(parents=True, exist_ok=True)
    (output / "home.html").write_text(page, encoding="utf-8")
    (output / "bookmarks.json").write_text(json.dumps(toolbar + bookmarks, indent=2, ensure_ascii=False) + "\n")
    for original, filename in ((wallpaper, "last-train.png"), (emblem, "ares.png")):
        if original and original.is_file():
            shutil.copyfile(original, output / filename)
    return len(sections), sum(len(g["links"]) for g in source["groups"]), len(toolbar)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--wallpaper", type=Path)
    parser.add_argument("--emblem", type=Path)
    args = parser.parse_args()
    print("Ares homepage: %d categories, %d resources, %d toolbar bookmarks" %
          build(args.output, args.wallpaper, args.emblem))
