# Quran library expansion — source candidates (2026-12-11)

The QuranEnc editions already bundled in the app are the initial publisher allowlist. The weekly Quran library workflow prepares review-only updates for those editions. This document is a research register, not permission to redistribute or an import of any candidate content.

| Source | Scope | Adoption decision |
| --- | --- | --- |
| [Tarteel QUL](https://github.com/TarteelAI/quranic-universal-library) / [resources](https://qul.tarteel.ai/resources) | Translations, tafsir, scripts, mushaf layouts, recitation and timing, morphology | First choice for resource discovery; confirm rights per resource |
| [QuranEnc](https://quranenc.com/en/home/api/) | Official publisher translations and explanatory editions | First choice for downloadable content under publisher terms; preserve version, text, notes and attribution |
| [Quran Foundation API](https://github.com/quran/qf-api-docs) | Translations, tafsir, verse data, word-by-word, audio | Server-side API integration only after terms review; keep credentials out of clients |
| [fawazahmed0/quran-api](https://github.com/fawazahmed0/quran-api) | 90+ languages and 400+ translation editions reported by project | Discovery and coverage comparison; source rights per edition |
| [risan/quran-json](https://github.com/risan/quran-json) | Quran scripts, translations, transliteration, audio links | Compare catalog and provenance; do not use generated transliteration as authoritative scripture |
| [spa5k/tafsir_api](https://github.com/spa5k/tafsir_api) | Multilingual tafsir JSON | Review original publisher rights and verse mappings |
| [m-alhamry/Quran-text-assets](https://github.com/m-alhamry/Quran-text-assets) | Versioned offline QuranEnc translation and tafsir packages | Reference implementation for validated downloadable editions |
| [ousmaan/quran-dataset](https://github.com/ousmaan/quran-dataset) | Quran text, translations and per-edition license records | Review evidence and verify original sources |
| [Tanzil](https://tanzil.net/docs/Text_License) | Verified Arabic Quran text | Preserve verbatim text, copyright notice and attribution; translation rights are separate |

## Integration policy

- Expand language coverage across all available licensed languages, with explicit priority for Arabic, Danish, German, English, Turkish, Bosnian, Sorani and Badini. Distinguish dialect and script; do not equate Kurmanji and Badini without evidence.
- A translation of meanings, translated tafsir, Arabic tafsir, and transliteration are different edition types. Never fabricate missing editions or translate the mushaf with AI.
- Approve original publisher, edition ID, rights, version and source URL before import. Deduplicate editions by publisher identity, language, script, version and content hash, not repository name.
- Validate canonical 114 surahs and 6,236 verse identities for full verse-aligned editions; preserve grouping for tafsir covering multiple verses. Verify checksums and reject invalid packages. Review source authenticity and changes separately from structural checks.
- Download optional editions rather than embedding all sources in APK/IPA. Keep an offline baseline, retain last known-good packages and plan rollback. Serve versioned catalogs from the project-owned HTTPS API; verify signed manifest and package hashes before replacing content. Treat all downloaded text and HTML as untrusted display data, never executable code.
- Automated publisher monitoring and proposed updates are not an in-app downloader or automatic release. Do not auto-merge scripture changes or unreviewed content. Require human verification and CI.
