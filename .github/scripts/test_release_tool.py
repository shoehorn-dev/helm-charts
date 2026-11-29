"""Tests for release_tool.py. Run: python -m unittest discover -s .github/scripts"""

import pathlib
import tempfile
import textwrap
import unittest

import release_tool as rt


def chart_yaml(changes: str, version: str = "1.2.3", app_version: str = '"1.2.0"', name: str = "shoehorn") -> str:
    body = textwrap.dedent(
        f"""\
        apiVersion: v2
        name: {name}
        version: {version}
        appVersion: {app_version}
        annotations:
          artifacthub.io/license: Apache-2.0
          artifacthub.io/changes: |
        """
    )
    return body + textwrap.indent(textwrap.dedent(changes), "    ")


GOOD = """\
- kind: fixed
  description: "The probe used HTTP against an HTTPS-only server: it now uses HTTPS."
- kind: added
  description: "ingress.hosts defaults to global.domain."
"""


def write(text: str) -> pathlib.Path:
    d = pathlib.Path(tempfile.mkdtemp())
    p = d / "Chart.yaml"
    p.write_text(text, encoding="utf-8")
    return p


class MetadataTest(unittest.TestCase):
    def test_reads_name_versions_and_tag(self):
        meta = rt.read_metadata(write(chart_yaml(GOOD, version="0.7.2", app_version='"0.7.0"')))
        self.assertEqual(meta.name, "shoehorn")
        self.assertEqual(meta.version, "0.7.2")
        self.assertEqual(meta.app_version, "0.7.0")
        self.assertEqual(meta.tag, "shoehorn-v0.7.2")

    def test_keeps_a_zero_padded_app_version_as_written(self):
        # appVersion "0.6.000" names the image tag v0.6.000; it must not be
        # read as a number or normalised.
        meta = rt.read_metadata(write(chart_yaml(GOOD, app_version='"0.6.000"', name="shoehorn-k8s-agent")))
        self.assertEqual(meta.app_version, "0.6.000")
        self.assertEqual(meta.tag, "shoehorn-k8s-agent-v1.2.3")

    def test_rejects_an_unquoted_app_version_that_yaml_reads_as_a_number(self):
        with self.assertRaisesRegex(rt.ReleaseError, "appVersion"):
            rt.read_metadata(write(chart_yaml(GOOD, app_version="1.2")))

    def test_rejects_a_version_that_is_not_semver(self):
        for bad in ("v1.2.3", "1.2", "latest"):
            with self.subTest(bad=bad), self.assertRaisesRegex(rt.ReleaseError, "version"):
                rt.read_metadata(write(chart_yaml(GOOD, version=bad)))

    def test_accepts_a_prerelease_version(self):
        self.assertEqual(rt.read_metadata(write(chart_yaml(GOOD, version="1.0.0-rc.1"))).version, "1.0.0-rc.1")


class ChangesTest(unittest.TestCase):
    def changes(self, block: str):
        return rt.read_changes(write(chart_yaml(block)))

    def test_reads_entries_in_order(self):
        entries = self.changes(GOOD)
        self.assertEqual([e.kind for e in entries], ["fixed", "added"])
        self.assertIn("HTTPS-only", entries[0].description)

    def test_rejects_a_missing_annotation(self):
        p = write('apiVersion: v2\nname: shoehorn\nversion: 1.2.3\nappVersion: "1.2.3"\nannotations: {}\n')
        with self.assertRaisesRegex(rt.ReleaseError, "artifacthub.io/changes"):
            rt.read_changes(p)

    def test_rejects_an_empty_list(self):
        with self.assertRaisesRegex(rt.ReleaseError, "no entries"):
            self.changes("[]\n")

    def test_rejects_an_unknown_kind(self):
        with self.assertRaisesRegex(rt.ReleaseError, "kind"):
            self.changes('- kind: improved\n  description: "x"\n')

    def test_rejects_a_missing_or_empty_description(self):
        for block in ("- kind: fixed\n", '- kind: fixed\n  description: ""\n', "- kind: fixed\n  description: 3\n"):
            with self.subTest(block=block), self.assertRaisesRegex(rt.ReleaseError, "description"):
                self.changes(block)

    def test_rejects_an_unknown_key(self):
        with self.assertRaisesRegex(rt.ReleaseError, "note"):
            self.changes('- kind: fixed\n  description: "x"\n  note: "y"\n')

    def test_rejects_the_same_entry_twice(self):
        with self.assertRaisesRegex(rt.ReleaseError, "twice"):
            self.changes('- kind: fixed\n  description: "Same."\n- kind: fixed\n  description: "Same."\n')

    def test_rejects_yaml_that_does_not_parse(self):
        # The Artifact Hub error on shoehorn 0.2.2: an unquoted description
        # containing ": " is not a string.
        with self.assertRaises(rt.ReleaseError):
            self.changes("- kind: fixed\n  description: probes: now HTTPS\n")

    def test_accepts_links(self):
        entries = self.changes(
            '- kind: security\n  description: "x"\n  links:\n    - name: Advisory\n      url: https://example.com/a\n'
        )
        self.assertEqual(entries[0].kind, "security")

    def test_rejects_a_link_without_a_url(self):
        with self.assertRaisesRegex(rt.ReleaseError, "links"):
            self.changes('- kind: security\n  description: "x"\n  links:\n    - name: Advisory\n')


class UnchangedSincePreviousTest(unittest.TestCase):
    def test_the_same_block_as_the_previous_release_is_an_error(self):
        current = write(chart_yaml(GOOD, version="1.2.4"))
        previous = write(chart_yaml(GOOD, version="1.2.3"))
        with self.assertRaisesRegex(rt.ReleaseError, "previous release"):
            rt.check_changes(current, previous)

    def test_a_new_block_passes(self):
        current = write(chart_yaml('- kind: added\n  description: "New thing."\n', version="1.2.4"))
        previous = write(chart_yaml(GOOD, version="1.2.3"))
        self.assertEqual(len(rt.check_changes(current, previous)), 1)

    def test_an_entry_carried_over_from_the_previous_release_is_an_error(self):
        # The block describes this release only. An entry left over from the
        # last one would be published again as if it were new.
        carried = GOOD + '- kind: added\n  description: "New thing."\n'
        current = write(chart_yaml(carried, version="1.2.4"))
        previous = write(chart_yaml(GOOD, version="1.2.3"))
        with self.assertRaisesRegex(rt.ReleaseError, "previous release"):
            rt.check_changes(current, previous)

    def test_no_previous_release_passes(self):
        self.assertEqual(len(rt.check_changes(write(chart_yaml(GOOD)), None)), 2)

    def test_a_previous_chart_with_an_unreadable_block_is_ignored(self):
        # Old releases carry blocks this tool would reject. They must not
        # stop a new release.
        previous = write(chart_yaml("- kind: fixed\n  description: probes: now HTTPS\n"))
        self.assertEqual(len(rt.check_changes(write(chart_yaml(GOOD)), previous)), 2)


class NotesTest(unittest.TestCase):
    def test_groups_entries_under_headings_in_a_fixed_order(self):
        entries = [
            rt.Change("fixed", "Fix one."),
            rt.Change("added", "Add one."),
            rt.Change("fixed", "Fix two."),
            rt.Change("security", "Sec one."),
        ]
        meta = rt.Metadata("shoehorn", "1.2.4", "1.2.0")
        notes = rt.release_notes(meta, entries, "shoehorn-v1.2.3")
        self.assertLess(notes.index("### Security"), notes.index("### Added"))
        self.assertLess(notes.index("### Added"), notes.index("### Fixed"))
        self.assertLess(notes.index("- Fix one."), notes.index("- Fix two."))
        self.assertIn("Changes since `shoehorn-v1.2.3`", notes)
        self.assertIn("oci://ghcr.io/shoehorn-dev/helm-charts/shoehorn --version 1.2.4", notes)
        self.assertIn("v1.2.0", notes, "the notes say which app version the chart installs")
        self.assertNotIn("### Removed", notes, "no heading for a kind with no entries")

    def test_first_release(self):
        notes = rt.release_notes(rt.Metadata("shoehorn", "1.0.0", "1.0.0"), [rt.Change("added", "x")], None)
        self.assertNotIn("Changes since", notes)


if __name__ == "__main__":
    unittest.main()
