#!/usr/bin/env python3
"""Write a reflowable manuscript from the 500 cuneiform learning entries."""

from html import escape
import json
from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
GLYPHS = re.compile(r"([\U00012000-\U0001254F]+)")
SIGN_EQUATION = re.compile(r"\\SignEquation\{(\d+)\}\{(\d+)\}\{(\d+)\}")
ALPHABET = str.maketrans({"Š": "S~", "Ḫ": "H~", "Ĝ": "G~", "Ŋ": "G~", "Ù": "U", "Ú": "U"})


def text(value):
    return GLYPHS.sub(r'<span class="cuneiform">\1</span>', escape(str(value)))


def entry_link(order, label):
    return f'<a href="#sign-{order}">{text(label)}</a>'


def source_link(url, label):
    if url.startswith(("https://", "http://")):
        return f'<a href="{escape(url, quote=True)}">{text(label)}</a>'
    return text(url)


def guide():
    preamble = r"""
\newcommand{\ReferenceHeading}[1]{\chapter*{#1}}
\newcommand{\blue}[1]{#1}
\newcommand{\red}[1]{#1}
\newcommand{\Part}[2]{\href{\#sign-#1}{#2}}
\begin{document}
"""
    guide_text = (ROOT / "chapters/guide.tex").read_text()
    return subprocess.run(
        ["pandoc", "--from=latex", "--to=html"],
        input=preamble + guide_text + r"\end{document}",
        capture_output=True, check=True, text=True,
    ).stdout


def sign_equation(path, entries):
    match = SIGN_EQUATION.search(path.read_text())
    if match is None:
        return ""
    terms = [
        entry_link(number, entries[number]["glyph"])
        for number in map(int, match.groups())
    ]
    return f'<p class="sign">{terms[0]} + {terms[1]} = {terms[2]}</p>'


def card(entry, entries, helpers):
    number = entry["order"]
    yield f'<h3 id="sign-{number}">{number}. {text(entry["keyword"])}</h3>'
    yield (
        f'<p class="sign">{text(entry["glyph"])} '
        f'<a href="#reading-{number}"><strong>{text(entry["sign_name"])}</strong></a></p>'
    )
    yield f'<p class="mnemonic">{text(entry["mnemonic"])}</p>'
    readings = []
    if reading := entry.get("selected_reading"):
        readings.append(text(reading))
    readings.append(text(" ".join(entry["codepoints"])))
    if entry.get("rare_or_alternate"):
        readings.append("Alternate or uncommon")
    if entry.get("keyword_kind") == "visual":
        readings.append("Picture keyword")
    if entry["kind"] == "sequence":
        readings.append(f'{len(entry["codepoints"])} signs')
    yield f'<p class="reading"><span id="reading-{number}">' + " · ".join(readings) + "</span></p>"

    parts = []
    if (form := entry.get("graphical_form")) and form != entry["sign_name"]:
        parts.append(text(form))
    keywords = entry.get("component_keywords", {})
    for prerequisite in entry["prerequisites"]:
        component = entries[prerequisite]
        name = component["sign_name"]
        if name == "SAG@g" and "@g" in keywords:
            name = "@g"
        parts.append(entry_link(prerequisite, f'{name} {keywords.get(name, component["keyword"])}'))
    parts.extend(map(text, entry.get("introduced_helpers", [])))
    for helper in helpers.get(number, []):
        parts.append(entry_link(helper["introduced_at"], f'{helper["sign_name"]} {helper["keyword"]}'))
    if parts:
        yield '<p class="parts">' + " · ".join(parts) + "</p>"

    notes = dict.fromkeys(
        entry[key] for key in ("display_note", "caveat", "additional_notes", "evidence", "verified_meaning")
        if entry.get(key)
    )
    for note in notes:
        yield f'<p class="note">{text(note)}</p>'
    if sources := entry.get("sources"):
        references = (source_link(url, f"Source {i}") for i, url in enumerate(sources, start=1))
        yield '<p class="sources">' + " · ".join(references) + "</p>"


def index(entries, key, title):
    yield f"<h1>{title}</h1>"
    yield "<ul>"
    ordered = sorted(entries.values(), key=lambda entry: (entry[key].translate(ALPHABET).casefold(), entry["order"]))
    for entry in ordered:
        label = f'{entry[key]} — {entry["glyph"]} · {entry["order"]}'
        yield f'<li>{entry_link(entry["order"], label)}</li>'
    yield "</ul>"


def manuscript():
    volumes = [
        json.loads(path.read_text())
        for path in sorted((ROOT / "src").glob("sumerian-heisig-*.json"))
    ]
    entries = {entry["order"]: entry for volume in volumes for entry in volume["entries"]}
    orders = [entry["order"] for volume in volumes for entry in volume["entries"]]
    if orders != list(range(1, 501)):
        raise ValueError("Expected entries 1–500 in order")
    helpers = {}
    for volume in volumes:
        for helper in volume.get("new_helpers", []):
            if helper.get("sign_name") and helper.get("glyph") != entries[helper["introduced_at"]]["glyph"]:
                for order in helper.get("reused_at", []):
                    helpers.setdefault(order, []).append(helper)
    yield (
        '<!doctype html><html lang="en"><head><meta charset="utf-8">'
        '<title>Remembering Sumerian</title></head><body>'
    )
    yield "<h1>A Taste of Cun</h1><p>500 signs and written words</p><p>A Heisig-inspired learning order</p>"
    yield sign_equation(ROOT / "remembering-sumerian.tex", entries)
    yield guide()
    introduction = volumes[0]
    for key in ("scope", "visual_scope", "method"):
        yield f'<p>{text(introduction[key])}</p>'
    for note in introduction["notes"]:
        yield f'<p>{text(note)}</p>'
    yield "<h2>Construction types</h2><dl>"
    for key, definition in introduction["construction_types"].items():
        yield f"<dt>{text(key)}</dt><dd>{text(definition)}</dd>"
    yield "</dl>"

    for roman, volume in zip(("I", "II", "III", "IV", "V"), volumes, strict=True):
        first = volume["entries"][0]["order"]
        last = volume["entries"][-1]["order"]
        yield f"<h1>Volume {roman} · {first}–{last}</h1>"
        yield sign_equation(ROOT / f"chapters/{last}.tex", entries)
        if volume is not introduction:
            for note in dict.fromkeys([volume["scope"], *volume.get("scope_paragraphs", []), *volume.get("reference_notes", [])]):
                yield f'<p>{text(note)}</p>'
        for lesson in volume["sections"]:
            yield f'<h2>{lesson["number"]}. {text(lesson["title"])}</h2>'
            for order in range(lesson["first"], lesson["last"] + 1):
                yield from card(entries[order], entries, helpers)

    yield from index(entries, "keyword", "Keyword index")
    yield from index(entries, "sign_name", "Sign index")
    yield "<h1>General sources</h1><ul>"
    sources = {source["url"]: source["title"] for volume in volumes for source in volume["general_sources"]}
    for url, title in sources.items():
        yield f"<li>{source_link(url, title)}</li>"
    font_license = (ROOT / "fonts/Noto-LICENSE.txt").read_text(encoding="utf-8")
    yield f"</ul><h1>Font license</h1><pre>{escape(font_license)}</pre></body></html>"


if __name__ == "__main__":
    Path(sys.argv[1]).write_text("\n".join(manuscript()), encoding="utf-8")
