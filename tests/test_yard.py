#!/usr/bin/env python3

# SPDX-License-Identifier: MIT

import importlib.util
from importlib.machinery import SourceFileLoader
import json
import unittest
from itertools import permutations
from types import SimpleNamespace
from hypothesis import given
from hypothesis import strategies as st


loader = SourceFileLoader("yard", "./yard")
spec = importlib.util.spec_from_loader("yard", loader)
yard = importlib.util.module_from_spec(spec)
loader.exec_module(yard)

# fmt: off
SHA256_HASH = st.text(
    alphabet=["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f"],
    min_size=64,
    max_size=64,
)
# fmt: on
CRATE_VERSION = st.from_regex("[0-9]+.[0-9]+.[0-9]+", fullmatch=True)
CRATE_NAME = st.from_regex("[a-zA-Z0-9_-]{1,64}", fullmatch=True).filter(
    yard.is_valid_crate_name
)


class TestCrateSpec(unittest.TestCase):
    def test_good(self):
        @given(CRATE_NAME, st.one_of([SHA256_HASH, CRATE_VERSION]))
        def round_trip(crate_name, version_or_hash):
            raw_spec = f"{crate_name}@{version_or_hash}"
            spec = yard.CrateSpec.from_str(raw_spec)
            assert str(spec) == raw_spec

        round_trip()

    def test_bad(self):
        for raw_spec in ["", "@", "x@", "@x"]:
            with self.assertRaises(yard.Error):
                yard.CrateSpec.from_str(raw_spec)
        self.assertEqual("x@@", str(yard.CrateSpec.from_str("x@@")))


class TestCargoRegistry(unittest.TestCase):
    def test_get_download_url(self):
        MARKERS = ["crate", "version", "sha256-checksum"]
        for values in permutations(MARKERS):
            all_markers = {
                marker: "{" + value + "}" for marker, value in zip(MARKERS, values)
            }
            crate = SimpleNamespace()
            crate.name = all_markers["crate"]
            crate.vers = all_markers["version"]
            crate.cksum = all_markers["sha256-checksum"]
            config = SimpleNamespace()
            config.dl = "|".join(["{" + marker + "}" for marker in MARKERS])
            registry = yard.CargoRegistry("https://registry.local", config.dl)
            url = registry.get_download_url(crate)
            self.assertEqual(
                ["{" + value + "}" for value in values],
                list(url.split("|")),
            )

    def test_get_crate_prefix(self):
        for expected, crate_name in [
            ("1/a", "a"),
            ("2/ab", "ab"),
            ("3/a/abc", "abc"),
            ("ab/cd/abcd", "abcd"),
            ("ab/cd/abcde", "abcde"),
        ]:
            self.assertEqual(expected, yard.get_crate_prefix(crate_name))


if __name__ == "__main__":
    unittest.main()
