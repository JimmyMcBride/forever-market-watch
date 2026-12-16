# Beta release runbook

**Owner** — JimmyMcBride or the designated repository maintainer handles tags, publication, support and rollback. Assign a second tester to follow [setup and recovery](SUPPORT.md) with no prior project knowledge. Record the tester, date, client build, package digest and outcome in the release review.

**Scope** — One standalone Market Watch ZIP for Forever interface 16001. Forever Companion, Grind, Disenchanting and the legacy Python utility have separate delivery paths. See [beta notes](BETA.md) and [listing drafts](LISTINGS.md).

## Automatic main previews

Every successful push or merge to main publishes a GitHub prerelease. Pull requests only run checks. Choose WoW Forever in WowUp and use **Get Addons → Install from URL** with https://github.com/JimmyMcBride/forever-market-watch. Auto Update is optional. Review the GitHub channel settings when stable releases become available.

The source TOC sets the minimum version. CI queues releases, selects the next unused numeric patch when needed, and stamps an isolated archive before testing. The ZIP, runtime version, checksum, release.json and release title belong to that build. A rerun of a tagged commit produces no new publication. Use the installable ZIP, since GitHub source archives retain the baseline version. Keep the same folder name. Never replace assets under an existing version.

After a main release, independent GitHub Actions jobs download and verify that release ZIP before uploading it as a Forever 1.60.1 beta to CurseForge project `1879966` and Wago project `Q6aqjP6W`. CurseForge publishes after moderation. Configure repository secrets `CF_API_TOKEN` and `WAGO_API_TOKEN` for the respective author accounts. Keep these credentials out of source and logs.

If a catalog job fails, check the host for the exact version first. Retry only the failed job if the file is absent. Wago allows duplicate labels. Never rerun a successful upload to recover another host. A green upload confirms submission only. Verify the public listing and download separately.

The manual review instructions below apply to separately submitted releases and listings. Reserve a new version for manual drafts.

## Prepare a candidate

1. Review [license](../LICENSE) and [credits](../CREDITS.md). Resolve open redistribution questions for artwork, third-party data and host rules before publication. Require real, redacted Forever screenshots for listings. Keep the release in draft until these checks pass.
2. Run `git status --short --untracked-files=all` and review new files, diffs and ignored files. Include all required modules, empty data stubs, artwork, tests, scripts and docs in the reviewed commit. Exclude installed data, private settings, generated exports, logs, caches, local test results and archives. Do not stage everything blindly.
3. Align the TOC, README and beta notes with the intended version. Use a clean checkout with Python 3.10+ and Lua 5.1 on Linux. Run `python3 tools/check.py --tag v0.6.5`. This checks syntax, the ordered TOC, clean stubs, mock tests, ZIP contents, clean extraction, repeatability and the legacy installer in a temporary profile. Use `python3 tools/package.py` for an archive only.
4. Check the built ZIP against the previous release. Test standalone, with Auctionator, with Grind and with a matching optional desktop export. Cover empty data, loss of network, interrupted scans, market switching, login, reload, upgrades and restoration. Compare prices and quantities at a real auctioneer. Test both small and large UI scales and check frame times on a large house.
5. Block publication for leaked data, licensing uncertainty, corrupt saves, wrong markets, incorrect prices, Lua errors on supported paths, failed rollback, missing install files or failed checks. Keep the coordinated announcement on hold until the other launch owners confirm independent downloads and compatible versions.

## Tag and review

After review and explicit authorization, run **Market Watch checks and draft beta** from main with the exact new tag in the optional tag field. A blank field only tests. The alternative is to tag the approved clean commit on main manually. Protect the release tag pattern from untrusted pushes.

```sh
git tag -a v0.6.5 -m "Forever Market Watch 0.6.5 beta"
git push origin refs/tags/v0.6.5
```

Pull requests, pushes and manual workflow runs perform checks. A matching version tag also prepares a **draft prerelease** with the tested ZIP and SHA-256 file. The workflow never publishes it. Download all three draft assets into a fresh directory, run `sha256sum -c ForeverMarketWatch-0.6.5.zip.sha256`, compare to the local digest and repeat the independent install and new-user walkthrough. Confirm the release commit, notes, official links, data rights and screenshot approvals before the owner publishes. Verify the public download and checksum before announcing. Submit only to hosts supporting this client.

## Incident response

Pause announcements and any pending listings. Identify the affected versions and preserve sanitized reproduction steps. Withdraw the broken download or mark it unsafe, prominently link the last verified build and publish the [rollback steps](SUPPORT.md#upgrade-or-roll-back). Preserve existing tags and hashes. Reproduce the defect, add a regression test, prepare a new patch version and repeat verification. Track resolution through [GitHub Issues](https://github.com/JimmyMcBride/forever-market-watch/issues).

## WowUp GitHub updates

Build each version in its own directory. Upload `dist/release.json` alongside the versioned ZIP and checksum. The packaging tool reads the ZIP’s TOC to describe its exact filename, version, Forever flavor and interface 16001. The draft job checks this metadata and rejects a tag at or below any published vX.Y.Z release, including prereleases. Drafts are excluded. Never reassign a tag. The beta is a prerelease with Latest disabled.

Before publication, compare the three downloaded assets byte for byte with the reviewed build. After publication, verify the public release in WowUp using the Forever client and the beta channel. Test a fresh install and an update from the prior compatible build. Confirm the selected asset, installed TOC and backup recovery before recommending this channel.
