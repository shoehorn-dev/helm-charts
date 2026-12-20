"""Every example values file is rendered by the chart's examples test.

The docs tell customers to copy the example closest to their setup, and
shoehorn/tests/examples_test.yaml checks each one installs images that exist
(#899). It lists them by hand, so a new example would go unchecked without
this test.
"""

import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
CHART = ROOT / "shoehorn"


class ExamplesCoveredTest(unittest.TestCase):
    def test_every_example_is_in_the_examples_suite(self):
        suite = (CHART / "tests" / "examples_test.yaml").read_text(encoding="utf-8")
        examples = sorted(p.name for p in (CHART / "examples").glob("*.yaml"))
        self.assertTrue(examples, "no example values files found")
        missing = [name for name in examples if f"../examples/{name}" not in suite]
        self.assertEqual(missing, [], "add these to shoehorn/tests/examples_test.yaml")


if __name__ == "__main__":
    unittest.main()
