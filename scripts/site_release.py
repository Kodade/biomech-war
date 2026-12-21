"""Use the latest stable changelog entry in both MkDocs and the download page."""
import re
from pathlib import Path


def latest_tag(changelog):
    match = re.search(r"^## \[(\d+\.\d+\.\d+)\] - \d{4}-\d{2}-\d{2}$",
                      changelog.read_text(encoding="utf-8"), re.MULTILINE)
    if not match:
        raise ValueError("No dated stable release heading in CHANGELOG.md")
    return "v" + match.group(1)


def on_page_markdown(markdown, *, page, config, files):
    if "{{ release_tag }}" in markdown:
        tag = latest_tag(Path(config.docs_dir) / "CHANGELOG.md")
        return markdown.replace("{{ release_tag }}", tag)
    return markdown


if __name__ == "__main__":
    print(latest_tag(Path(__file__).resolve().parents[1] / "CHANGELOG.md"))
