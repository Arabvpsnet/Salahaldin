#!/usr/bin/env python3
"""Prepare unsigned, review-only QuranEnc download packs outside app assets.

No publishing, signing, or rewriting scripture. Unsupported archives are recorded
and excluded; the last published catalog must never be replaced by a failed run.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
from pathlib import Path
import re
import urllib.parse
import urllib.request

from import_quranenc_translations import (
    CATALOG_URL, HOME_URL, TERMS_URL, PublisherCards, encode, read_archive,
    require, sha256, verse_counts,
)

# Explicit publisher and dialect review; other GitHub datasets are NOT a license.
CANDIDATES = {
    "german_bubenheim": ("de", "Frank Bubenheim · Nadeem Elyas", False),
    "bosnian_korkut": ("bs", "Besim Korkut", False),
    "turkish_mokhtasar": ("tr", "Tafsir Center for Quranic Studies", True),
    "bosnian_mokhtasar": ("bs", "Tafsir Center for Quranic Studies", True),
    "kurdish_mokhtasar": ("ckb", "Tafsir Center for Quranic Studies", True),
    "dutch_center": ("nl", "Rowwad Translation Center", False),
    "albanian_rwwad": ("sq", "Rowwad Translation Center", False),
    "russian_rwwad": ("ru", "Rowwad Translation Center", False),
    "swedish_rwwad": ("sv", "Rowwad Translation Center", False),
    "chinese_makin": ("zh", "Muhammad Makin", False),
    "japanese_saeedsato": ("ja", "Saeed Sato", False),
}
MAX_SOURCE = 100 * 1024 * 1024
MAX_PACK = 24 * 1024 * 1024
HOSTS = {"quranenc.com", "www.quranenc.com", "d.quranenc.com"}


def validate_url(url):
    parsed = urllib.parse.urlsplit(url)
    require(parsed.scheme == "https" and parsed.hostname in HOSTS
            and parsed.port in (None, 443) and not parsed.username
            and not parsed.password and not parsed.fragment,
            "Untrusted publisher URL")


class PublisherRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch(url, limit=MAX_SOURCE):
    validate_url(url)
    request = urllib.request.Request(url, headers={"User-Agent": "Salahaldin-Quran-Library/1.0"})
    with urllib.request.build_opener(PublisherRedirects()).open(request, timeout=45) as response:
        validate_url(response.geturl())
        require(response.status == 200, "Publisher did not return HTTP 200")
        raw = response.read(limit + 1)
        require(len(raw) <= limit, "Publisher response exceeds size limit")
        return raw


def metadata(key, language, cards, api):
    row = api.get(key)
    if row is not None:
        require(row.get("language_iso_code") in ({language, "ku"} if language == "ckb" else {language}),
                "Publisher language identity mismatch")
        if row.get("database_url"):
            require(row["database_url"] == f"https://quranenc.com/downloads/sqlite/{key}.zip",
                    "Publisher archive URL changed")
    try:
        card = cards.metadata(key)
    except ValueError:
        require(row is not None, "Edition not present in the official publisher catalog")
        card = {k: row.get(k) for k in ("title", "description", "version")}
    require(isinstance(card.get("title"), str) and card["title"].strip()
            and isinstance(card.get("version"), str)
            and re.fullmatch(r"[0-9]{1,6}(?:\.[0-9]{1,6}){1,5}", card["version"]),
            "Publisher title/version unavailable")
    if row is not None and row.get("version"):
        require(row["version"] == card["version"], "Publisher version changed during import")
    return card, row


def prepare(key, spec, counts, cards, api, output, terms_hash):
    language, publisher, is_tafsir = spec
    card, row = metadata(key, language, cards, api)
    archive_url = f"https://quranenc.com/downloads/sqlite/{key}.zip"
    archive = fetch(archive_url)
    chapters, sqlite, members = read_archive(archive, key, counts)
    source = {
        "languageCode": language, "editionKey": key, "title": card["title"],
        "publisher": publisher, "version": card["version"],
        "sourceUrl": f"https://quranenc.com/en/browse/{key}",
        "isTafsir": is_tafsir,
    }
    provenance = {
        "provider": "QuranEnc.com", "termsUrl": TERMS_URL,
        "termsSha256": terms_hash, "archiveUrl": archive_url,
        "archiveSha256": sha256(archive), "sqliteSha256": sha256(sqlite),
        "archiveMembers": members, "publisherCard": card, "apiMetadata": row,
    }
    raw = encode({"schemaVersion": 1, "source": source, "chapters": chapters,
                  "sourceProvenance": provenance})
    require(len(raw) <= MAX_PACK, "Complete edition exceeds app package limit")
    restored = json.loads(raw)["chapters"]
    require(restored == {str(s): chapter for s, chapter in chapters.items()},
            "Pack serialization altered publisher content")
    require(sum(len(chapter) for chapter in restored.values()) == 6236,
            "Incomplete edition")
    digest = sha256(raw)
    folder = output / "packs" / key
    folder.mkdir(parents=True, exist_ok=True)
    (folder / (digest + ".json")).write_bytes(raw)
    # Retain original publisher exports for transcript and attribution review.
    evidence = output / "evidence"
    evidence.mkdir(exist_ok=True)
    (evidence / (key + ".zip")).write_bytes(archive)
    return {"source": source, "sha256": digest, "bytes": len(raw)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    require(not output.exists() or not any(output.iterdir()), "Use an empty candidate directory")
    output.mkdir(parents=True, exist_ok=True)
    counts, canonical = verse_counts()
    home = fetch(HOME_URL, 12 * 1024 * 1024)
    terms = fetch(TERMS_URL, 12 * 1024 * 1024)
    api_raw = fetch(CATALOG_URL, 12 * 1024 * 1024)
    cards = PublisherCards()
    cards.feed(home.decode("utf-8"))
    api = {row["key"]: row for row in json.loads(api_raw)["translations"]}
    evidence = output / "evidence"
    evidence.mkdir(exist_ok=True)
    (evidence / "terms.html").write_bytes(terms)
    (evidence / "catalog.json").write_bytes(api_raw)
    (evidence / "publisher.html").write_bytes(home)
    ready = []
    failed = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        tasks = {pool.submit(prepare, key, spec, counts, cards, api,
                             output, sha256(terms)): key
                 for key, spec in CANDIDATES.items()}
        for future in concurrent.futures.as_completed(tasks):
            key = tasks[future]
            try:
                item = future.result()
                ready.append(item)
                print("Verified candidate:", key, item["source"]["version"], flush=True)
            except Exception as error:
                failed.append({"id": key, "reason": str(error)[:400]})
                print("Excluded candidate:", key, str(error)[:400], flush=True)
    # No signature: the application must reject these candidates until reviewed.
    (output / "catalog.payload.json").write_bytes(encode({
        "schemaVersion": 1,
        "editions": sorted(ready, key=lambda x: x["source"]["editionKey"]),
    }))
    (output / "review-report.json").write_bytes(encode({
        "status": "UNSIGNED_REVIEW_ONLY", "canonicalIndexSha256": canonical,
        "termsUrl": TERMS_URL, "termsSha256": sha256(terms),
        "verified": [item["source"]["editionKey"] for item in ready],
        "excluded": sorted(failed, key=lambda x: x["id"]),
    }))
    print(f"Prepared {len(ready)} unsigned candidates; excluded {len(failed)}", flush=True)
    require(bool(ready), "No complete candidate edition was produced")


if __name__ == "__main__":
    main()
