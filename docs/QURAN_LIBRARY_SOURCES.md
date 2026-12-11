# Quran library expansion and update policy

## Candidate sources (not installed by this document)

| Source | Use | Rights gate |
|---|---|---|
| https://quranenc.com/en/home/api/ | Primary official translations and tafsir | Preserve publisher attribution, version, original text and notes; review current terms |
| https://github.com/TarteelAI/quranic-universal-library | Tafsir, translations, fonts, recitations | Review rights per resource |
| https://github.com/fawazahmed0/quran-api | Broad multilingual discovery | Per-edition redistribution permission required |
| https://github.com/spa5k/tafsir_api | Multilingual tafsir candidates | Verify publishers and rights per edition |
| https://github.com/risan/quran-json | Structured editions and metadata | Verify original sources and rights |
| https://github.com/ousmaan/quran-dataset | Rights-classified translation candidates | Independently verify original license |
| https://github.com/m-alhamry/Quran-text-assets | QuranEnc offline resources | Verify upstream provenance |
| https://github.com/0xdolan/kurdish_quran | Badini and Sorani candidates | Do not redistribute without rights confirmation |
| https://github.com/quran/qf-api-docs | Quran Foundation content sync | API access and redistribution are separate |

## Automatic update preparation

The weekly Quran library workflow compares publisher versions for the 13 already installed QuranEnc editions. It validates existing assets, downloads updates only when a newer edition is reported, validates all canonical verse identities, hashes and footnotes, and produces a candidate artifact plus a draft PR if repository settings allow Actions to create pull requests. No automatic merge or app publication. Review rights, attribution, publisher changes and CI before acceptance. Bot-created PRs may require explicit CI triggering. Other candidate sources remain discovery-only pending review; this workflow does not modify the Arabic mushaf, fetch executable upstream code, or add unverified editions. Installed mobile apps require a new release to receive bundled updates; an in-app signed content-pack downloader is future work.

Dependency maintenance remains separate via existing Dependabot and security audits. Prefer compatible changes; major upgrades require compatibility testing. Do not ignore security advisories or replace Quran texts with AI-generated content.
