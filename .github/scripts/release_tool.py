"""Checks and text for a chart release. Chart.yaml is the source of truth.

A release publishes a chart exactly as it is on main: the version, the
appVersion and the artifacthub.io/changes block are read from Chart.yaml and
never rewritten. This tool reads them, refuses a block Artifact Hub would
reject or that was not updated for this release, and writes the release notes
from it.

Commands (see RELEASING.md):
  metadata <chart-dir>                      print name, version, app_version, tag
  check    <chart-dir> [--previous FILE]    validate the changes block
  notes    <chart-dir> [--previous-tag TAG] print the release notes
"""

from __future__ import annotations

import argparse
import dataclasses
import pathlib
import re
import sys

import yaml

CHANGES_ANNOTATION = "artifacthub.io/changes"

# The kinds Artifact Hub accepts, in the order the release notes list them.
KINDS = ("security", "added", "changed", "deprecated", "removed", "fixed")
HEADINGS = {
    "security": "Security",
    "added": "Added",
    "changed": "Changed",
    "deprecated": "Deprecated",
    "removed": "Removed",
    "fixed": "Fixed",
}
ENTRY_KEYS = {"kind", "description", "links"}

VERSION_RE = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$")


class ReleaseError(Exception):
    """The chart is not in a state that can be released."""


@dataclasses.dataclass(frozen=True)
class Metadata:
    name: str
    version: str
    app_version: str

    @property
    def tag(self) -> str:
        return f"{self.name}-v{self.version}"


@dataclasses.dataclass(frozen=True)
class Change:
    kind: str
    description: str


def _load(chart_file: pathlib.Path) -> dict:
    try:
        data = yaml.safe_load(chart_file.read_text(encoding="utf-8"))
    except yaml.YAMLError as err:
        raise ReleaseError(f"{chart_file} is not valid YAML: {err}") from err
    if not isinstance(data, dict):
        raise ReleaseError(f"{chart_file} is not a chart file")
    return data


def _version_field(data: dict, key: str, chart_file: pathlib.Path) -> str:
    value = data.get(key)
    # An unquoted 1.2 is a float and an unquoted 1 an int: the text that was
    # written is gone, so a tag built from it could be wrong. Insist on a string.
    if not isinstance(value, str) or not VERSION_RE.match(value):
        raise ReleaseError(
            f"{chart_file}: {key} must be a version like 1.2.3 (quote it if YAML would read it as a number), got {value!r}"
        )
    return value


def read_metadata(chart_file: pathlib.Path) -> Metadata:
    data = _load(chart_file)
    name = data.get("name")
    if not isinstance(name, str) or not name:
        raise ReleaseError(f"{chart_file}: name is missing")
    return Metadata(
        name=name,
        version=_version_field(data, "version", chart_file),
        app_version=_version_field(data, "appVersion", chart_file),
    )


def read_changes(chart_file: pathlib.Path) -> list[Change]:
    """Return the changes block, or raise if Artifact Hub would not accept it."""
    annotations = _load(chart_file).get("annotations") or {}
    raw = annotations.get(CHANGES_ANNOTATION)
    if raw is None:
        raise ReleaseError(f"{chart_file}: the {CHANGES_ANNOTATION} annotation is missing")
    try:
        entries = yaml.safe_load(raw) if isinstance(raw, str) else raw
    except yaml.YAMLError as err:
        raise ReleaseError(
            f"{chart_file}: {CHANGES_ANNOTATION} is not valid YAML. Put each description in double quotes. {err}"
        ) from err
    if not isinstance(entries, list) or not entries:
        raise ReleaseError(f"{chart_file}: {CHANGES_ANNOTATION} has no entries; describe what this release changes")

    changes: list[Change] = []
    seen: set[tuple[str, str]] = set()
    for number, entry in enumerate(entries, start=1):
        where = f"{chart_file}: {CHANGES_ANNOTATION} entry {number}"
        if not isinstance(entry, dict):
            raise ReleaseError(f"{where} must have a kind and a description")
        unknown = set(entry) - ENTRY_KEYS
        if unknown:
            raise ReleaseError(f"{where} has unknown keys: {', '.join(sorted(map(str, unknown)))}")
        kind = entry.get("kind")
        if kind not in KINDS:
            raise ReleaseError(f"{where}: kind must be one of {', '.join(KINDS)}, got {kind!r}")
        description = entry.get("description")
        if not isinstance(description, str) or not description.strip():
            raise ReleaseError(f"{where}: description must be a non-empty string (put it in double quotes)")
        links = entry.get("links", [])
        if not isinstance(links, list) or not all(
            isinstance(link, dict) and isinstance(link.get("name"), str) and isinstance(link.get("url"), str)
            for link in links
        ):
            raise ReleaseError(f"{where}: links must be a list of entries with a name and a url")
        change = Change(kind, description.strip())
        key = (change.kind, change.description)
        if key in seen:
            raise ReleaseError(f"{where} appears twice: {change.description[:80]}")
        seen.add(key)
        changes.append(change)
    return changes


def check_changes(chart_file: pathlib.Path, previous_chart_file: pathlib.Path | None) -> list[Change]:
    """Validate the block and make sure it was written for this release.

    previous_chart_file is Chart.yaml as it was at the previous release. No
    entry of the current block may come from it: the block describes one
    release, and an entry left over from the last one would be published
    again as new. A previous block this tool cannot read (old releases have
    them) is ignored.
    """
    changes = read_changes(chart_file)
    if previous_chart_file is None:
        return changes
    try:
        previous = set(read_changes(previous_chart_file))
    except ReleaseError:
        return changes
    carried = [change for change in changes if change in previous]
    if carried:
        listed = "\n".join(f"  - {change.kind}: {change.description[:100]}" for change in carried)
        raise ReleaseError(
            f"{chart_file}: {CHANGES_ANNOTATION} still has entries from the previous release.\n"
            f"Replace the block with what this release changes. Left over:\n{listed}"
        )
    return changes


def release_notes(meta: Metadata, changes: list[Change], previous_tag: str | None) -> str:
    lines = ["## Changelog", ""]
    if previous_tag:
        lines += [f"Changes since `{previous_tag}`:", ""]
    for kind in KINDS:
        of_kind = [change for change in changes if change.kind == kind]
        if not of_kind:
            continue
        lines += [f"### {HEADINGS[kind]}", ""]
        lines += [f"- {change.description}" for change in of_kind]
        lines.append("")
    oci = f"oci://ghcr.io/shoehorn-dev/helm-charts/{meta.name}"
    lines += [
        f"Installs app version `v{meta.app_version}` by default.",
        "",
        "## Installation",
        "",
        "```bash",
        f"helm install {meta.name} {oci} --version {meta.version}",
        "```",
        "",
        "## Upgrade",
        "",
        "```bash",
        f"helm upgrade {meta.name} {oci} --version {meta.version}",
        "```",
        "",
    ]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("metadata", "check", "notes"):
        command = sub.add_parser(name)
        command.add_argument("chart_dir", type=pathlib.Path)
    sub.choices["check"].add_argument("--previous", type=pathlib.Path, help="Chart.yaml at the previous release")
    sub.choices["notes"].add_argument("--previous-tag", default="")
    args = parser.parse_args(argv)

    chart_file = args.chart_dir / "Chart.yaml"
    try:
        if args.command == "metadata":
            meta = read_metadata(chart_file)
            print(f"name={meta.name}")
            print(f"version={meta.version}")
            print(f"app_version={meta.app_version}")
            print(f"tag={meta.tag}")
        elif args.command == "check":
            changes = check_changes(chart_file, args.previous)
            print(f"{chart_file}: {len(changes)} change entries, ok")
        else:
            print(release_notes(read_metadata(chart_file), read_changes(chart_file), args.previous_tag or None))
    except ReleaseError as err:
        print(f"error: {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
