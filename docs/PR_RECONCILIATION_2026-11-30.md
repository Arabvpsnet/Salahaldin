# Open pull request reconciliation — 2026-11-30

Integration: [PR #43](https://github.com/Arabvpsnet/Salahaldin/pull/43). Release tracking: [issue #11](https://github.com/Arabvpsnet/Salahaldin/issues/11). Main is unchanged.

| Source PR | Proposal | Integration treatment |
| --- | --- | --- |
| #9 | Six Quran editions and offline recitation | Source files and tests retained byte-for-byte; merge conflict reconciled |
| #43 | Earlier 16 dependency integrations | Existing implementation and migration fixes retained |
| #44, #56, #57 | Capacitor core, CLI and Android 8.6.3 | Updated together |
| #45 | TV Vite 8.4.0 | Manifest and npm lock resolved together |
| #47 | Laravel 13.44.1 | Framework package updated while retaining patched Symfony dependencies |
| #48, #49, #51 | Server rtlcss 4.4.0, vue-i18n 11.4.24, Vite 8.4.0 | Preserved the tested frontend wave from #59 |
| #50 | TV Vitest 5.1.2 | Updated with TV dependencies |
| #52 | TV puppeteer-core 25.19.0 | Updated with TV dependencies |
| #53 | Sentry Flutter 10.7.0 | Resolved with the complete mobile dependency graph |
| #54 | TV lucide 1.82.0 | Updated with TV dependencies |
| #55 | Cupertino icons 2.0.0 | Resolved with mobile dependencies |
| #58 | flutter_svg 2.5.1 | Resolved with mobile dependencies |
| #59 | Server frontend integration | Imported build job and compatible lock changes |
| #61 | Comprehensive audit | Retained read-only audit; corrected Flutter version and warning-strict backend test setup |
| #62 | Symfony remediation | Patched lock retained; completed one-off write-enabled publisher removed |

## Conflict resolution

The cache test now uses custom mosque names and verifies cache invalidation independently of the fallback branding rewrite. This preserves application behavior and tests the actual cache contract. No production service logic was changed for this conflict.

Dependency proposals are consolidated instead of merging stale lockfiles independently. No failing audit is ignored, no test is disabled to pass a dependency upgrade, and no deployment is performed.

## Reader review fixes

- Scrollable Quran tabs use content widths instead of an infinite expanding width.
- Edition/surah changes discard previous future snapshots until the new verses finish loading, preventing incorrect attribution.
- The licensed reader follows the controller's current surah and retains the chosen edition when navigation temporarily disposes the tab view.
- Three widget regressions cover edition/surah loading and RTL tab layout at 320px and 768px.
- Mobile CI enforces the committed dependency lockfile.

## Validation

- Local: three reader widget regressions; Flutter dependency lock resolution; TV TypeScript check, 175 tests, production build; server frontend production build; nine Python contract tests; secret scan with zero findings; both npm dependency audits with zero vulnerabilities.
- GitHub: final integration checks, full Laravel regressions and MySQL installation checks, Flutter analysis/tests, dependency audits, Android mobile and TV debug builds must pass on the final head.
- Final check results and any remaining blockers are recorded in PR #43 and issue #11.

## Remaining release gates

Human review, real Android/iOS device QA, an iOS build, HTTPS staging verification, and the redistribution permission records remain required by issue #11. Successful CI does not establish these gates. Keep main unchanged until approval and required evidence are available.
