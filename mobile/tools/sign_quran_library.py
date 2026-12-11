#!/usr/bin/env python3
"""Sign only individually approved, verified Quran download packs.

Run on a trusted signing machine after publisher/content/licence review. The
private key is never copied, committed, embedded in the app, or sent to CI.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from import_quranenc_translations import encode, require, verse_counts

MAX_PACK = 24 * 1024 * 1024
ID = re.compile(r"[a-z0-9_]{2,100}")
DIGEST = re.compile(r"[a-f0-9]{64}")


def verify_pack(root, row, counts):
    source = row["source"]
    key = source["editionKey"]
    digest = row["sha256"]
    require(isinstance(key, str) and ID.fullmatch(key)
            and isinstance(digest, str) and DIGEST.fullmatch(digest),
            "Invalid edition or package identity")
    require(source["sourceUrl"] == f"https://quranenc.com/en/browse/{key}",
            "Unexpected publisher origin")
    path = root / "packs" / key / (digest + ".json")
    require(path.is_file() and 0 < path.stat().st_size <= MAX_PACK
            and path.stat().st_size == row["bytes"], "Invalid package size")
    raw = path.read_bytes()
    require(hashlib.sha256(raw).hexdigest() == digest, "Changed package hash")
    pack = json.loads(raw)
    require(pack["schemaVersion"] == 1 and pack["source"] == source,
            "Pack source does not match catalog")
    chapters = pack["chapters"]
    require(set(chapters) == {str(s) for s in counts}, "Incomplete edition")
    for surah, count in counts.items():
        chapter = chapters[str(surah)]
        require(set(chapter) == {str(a) for a in range(1, count + 1)},
                "Incomplete chapter")
        for verse in chapter.values():
            require(set(verse) == {"translation", "footnotes"}
                    and isinstance(verse["translation"], str)
                    and verse["translation"].strip()
                    and isinstance(verse["footnotes"], str)
                    and "\x00" not in verse["translation"]
                    and "\x00" not in verse["footnotes"],
                    "Invalid published verse or footnote")
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--private-key", required=True, type=Path)
    parser.add_argument("--approve-edition", required=True, action="append",
                        help="Exact ID reviewed by the responsible publisher/content reviewer")
    args = parser.parse_args()
    require(args.private_key.is_file(), "Private signing key not found")
    require(not args.output.exists(), "Use a new empty publication directory")
    manifest = json.loads((args.candidate / "catalog.payload.json").read_bytes())
    require(manifest["schemaVersion"] == 1, "Unsupported candidate")
    counts, _ = verse_counts()
    approved = set(args.approve_edition)
    rows = [row for row in manifest["editions"] if row["source"]["editionKey"] in approved]
    require(len(rows) == len(approved) and
            {row["source"]["editionKey"] for row in rows} == approved,
            "Approved IDs absent or duplicated")
    paths = [verify_pack(args.candidate, row, counts) for row in rows]
    payload = encode({"schemaVersion": 1, "editions": rows})
    with tempfile.TemporaryDirectory(prefix="quran-sign-") as directory:
        path = Path(directory)
        message = path / "payload"
        signature = path / "signature"
        message.write_bytes(payload)
        public_der = subprocess.check_output([
            "openssl", "pkey", "-in", str(args.private_key), "-pubout", "-outform", "DER",
        ])
        prefix = bytes.fromhex("302a300506032b6570032100")
        require(public_der.startswith(prefix) and len(public_der) == len(prefix) + 32,
                "Signing key must be Ed25519")
        subprocess.run(["openssl", "pkeyutl", "-sign", "-rawin",
                        "-inkey", str(args.private_key), "-in", str(message),
                        "-out", str(signature)], check=True)
        signed = signature.read_bytes()
        require(len(signed) == 64, "Invalid Ed25519 signature")
        envelope = encode({
            "payload": base64.b64encode(payload).decode("ascii"),
            "signature": base64.b64encode(signed).decode("ascii"),
        })
        require(len(envelope) <= 512 * 1024, "Catalog exceeds app limit")
        args.output.mkdir(parents=True)
        for source in paths:
            target = args.output / source.relative_to(args.candidate)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
        (args.output / "catalog.json").write_bytes(envelope)
        print("QURAN_LIBRARY_PUBLIC_KEY=" + base64.b64encode(public_der[-32:]).decode("ascii"))
        print("Signed reviewed editions:", ", ".join(sorted(approved)))


if __name__ == "__main__":
    main()
