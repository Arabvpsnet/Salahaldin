"""Offline regression tests for the QuranEnc weekly refresh."""
import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import import_quranenc_translations as importer


class PublisherRefreshTest(unittest.TestCase):
    def setUp(self):
        self.keys = {"ku": "kurdish_bamoki", "de": "german_rwwad", "ar": "arabic_moyassar"}
        self.cards = importer.PublisherCards()
        for key, version in (("kurdish_bamoki", "1.0.0"), ("arabic_moyassar", "1.0.0")):
            self.cards.feed(f'<div class="tab_card"><h2>{key}</h2><small>Description</small>'
                            f'<a href="https://quranenc.com/en/browse/{key}">Browse</a>'
                            f'01/01/2025 - V{version}</div>')
        self.api = {self.keys[lang]: self.entry(lang, version)
                    for lang, version in (("ku", "1.1.1"), ("de", "1.1.5"))}
        self.manifest = {"schemaVersion": 1, "sources": {
            lang: {"editionKey": key, "languageCode": lang, "version": version,
                   "metadataProvenance": {"apiMetadata": self.api.get(key)}}
            for (lang, key), version in zip(self.keys.items(), ("1.1.1", "1.0.16", "1.0.0"))
        }}
        editions = {lang: (key, "Publisher") for lang, key in self.keys.items()}
        patcher = patch.object(importer, "EDITIONS", editions)
        patcher.start()
        self.addCleanup(patcher.stop)

    def entry(self, language, version):
        key = self.keys[language]
        return {"key": key, "language_iso_code": language, "version": version,
                "title": "Title", "description": "Description",
                "database_url": f"https://quranenc.com/downloads/sqlite/{key}.zip"}

    def test_stale_kurdish_card_does_not_block_german_update(self):
        self.assertEqual(self.cards.metadata("kurdish_bamoki")["version"], "1.0.0")
        self.assertEqual(importer.check_updates(self.manifest, self.cards, self.api),
                         ["german_rwwad"])

    def test_checked_cli_is_read_only(self):
        with tempfile.TemporaryDirectory() as work:
            output = Path(work)
            original = json.dumps(self.manifest)
            (output / "manifest.json").write_text(original)
            html = ('<div class="tab_card"><h2>Arabic tafsir</h2><small>Description</small>'
                    '<a href="https://quranenc.com/en/browse/arabic_moyassar">Browse</a>'
                    '01/01/2025 - V1.0.0</div>')
            responses = {importer.CATALOG_URL: json.dumps({"translations": list(self.api.values())}).encode(),
                         importer.HOME_URL: html.encode()}
            stream = io.StringIO()
            args = ["importer", "--check-updates", "--output", str(output)]
            with patch.object(importer, "download", side_effect=responses.__getitem__), \
                    patch("sys.argv", args), contextlib.redirect_stdout(stream):
                importer.main()
            self.assertEqual(json.loads(stream.getvalue()), ["german_rwwad"])
            self.assertEqual(set(output.iterdir()), {output / "manifest.json"})
            self.assertEqual((output / "manifest.json").read_text(), original)

    def test_real_regression_from_authoritative_api_is_rejected(self):
        self.api["kurdish_bamoki"]["version"] = "1.0.9"
        with self.assertRaisesRegex(ValueError, "version regression: kurdish_bamoki"):
            importer.check_updates(self.manifest, self.cards, self.api)

    def test_missing_api_entry_does_not_silently_switch_to_html(self):
        del self.api["kurdish_bamoki"]
        with self.assertRaisesRegex(ValueError, "missing from the publisher API: kurdish_bamoki"):
            importer.check_updates(self.manifest, self.cards, self.api)

    def test_changed_archive_location_is_rejected(self):
        self.api["german_rwwad"]["database_url"] = "https://example.test/german.zip"
        with self.assertRaisesRegex(ValueError, "archive URL changed: german_rwwad"):
            importer.check_updates(self.manifest, self.cards, self.api)

    def test_equivalent_version_formats_do_not_trigger_refresh(self):
        self.api["german_rwwad"]["version"] = "1.0.16.0"
        self.assertEqual(importer.check_updates(self.manifest, self.cards, self.api), [])

    def test_duplicate_publisher_key_is_rejected(self):
        entry = self.entry("de", "1.1.5")
        with self.assertRaisesRegex(ValueError, "Duplicate edition key"):
            importer.catalogue_by_key(json.dumps({"translations": [entry, entry]}))


if __name__ == "__main__":
    unittest.main()
