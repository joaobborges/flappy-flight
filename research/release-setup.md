# Release setup for Forever on CurseForge and Wago (issue #7)

Date: 2026-12-09. Scope: phase 5 of `docs/plan.md` (package with the BigWigs packager, publish on CurseForge and Wago). Target: WoW: Forever, interface 16001.

## Short answer

- The BigWigs packager (`BigWigsMods/packager@v2`, which is v2.7.0) supports Forever. A TOC with `## Interface: 16001` is enough. The packager maps it to game version `1.60.1` and uploads it as Forever to CurseForge (game version type 88568) and to Wago (`supported_forever_patches: ["1.60.1"]`).
- You need two project IDs in the TOC (`## X-Curse-Project-ID`, `## X-Wago-ID`) and two repository secrets (`CF_API_TOKEN`, `WAGO_API_TOKEN`). `GITHUB_TOKEN` comes from Actions. The workflow needs `permissions: contents: write`.
- You must create the CurseForge project and the Wago project by hand first. The packager only uploads files to projects that exist.

## 1. How the packager handles Forever (checked in the source)

Source: `release.sh` at tag v2.7.0. I confirmed with `git ls-remote` that tag `v2` and tag `v2.7.0` point to the same commit, `01e8631a69c69d7654c788d152630d5fed9e3812`. So `BigWigsMods/packager@v2` runs this code.
Permalink base: https://github.com/BigWigsMods/packager/blob/01e8631a69c69d7654c788d152630d5fed9e3812/release.sh

| Fact | Where in `release.sh` (v2.7.0) |
|---|---|
| An interface number `16???` is game type `forever`. | `toc_to_type()`, line 212 |
| The interface number becomes a version string as `major.minor.patch`: `16001` becomes `1.60.1`. | line 1377 (`printf "%d.%d.%d"`) |
| `-g forever` and `-g camelot` both select Forever. `-g 1.60.x` also selects Forever. | lines 306-323 |
| The CurseForge game version type ID for Forever is `88568`. Retail is 517, classic 67408. | `upload_curseforge()`, line 2909 |
| The packager fetches the CurseForge version list from `$project_site/api/game/wow/versions` and picks the matching name, or the closest earlier version. | lines 2890-2925 |
| The Wago upload reads `https://addons.wago.io/api/data/game` and sends `supported_forever_patches`. | `upload_wago()`, lines 3134-3169 |
| Per-flavor TOC suffix that the packager knows for Forever: `_Camelot` / `-Camelot`. It does **not** look for `_Forever.toc`. | lines 1187, 1424, 2014 |
| A `_Mainline.toc` can hold retail and Forever interface numbers together. | lines 1242-1253 |
| Build keywords `@version-forever@` / `@non-version-forever@` exist for Lua, XML and TOC files. | lines 1924-1991 |
| WoWInterface: v2.7.0 prints a warning and skips Forever ("titan\|forever ... not supported"). The master branch (after v2.7.0) maps `forever` to WoWInterface type "Forever". | v2.7.0 line ~3026; master line 3028 |
| Token variables: `CF_API_TOKEN` (old name `CF_API_KEY`, deprecated), `WAGO_API_TOKEN`, `WOWI_API_TOKEN`, `GH_API_TOKEN` or `GITHUB_API_TOKEN` (old name `GITHUB_OAUTH`, deprecated). | lines 506-512 |
| Release type from the tag: a tag with "alpha" is alpha, with "beta" is beta, other tags are release. An untagged commit is alpha. | lines 851-862 |
| If the Wago ID or the Wago token is empty, the Wago upload is skipped (no error). | line 3129 |
| An ID of `0` (for example `-a 0`) unsets the TOC value. | line 1482 |

README (same repo): https://github.com/BigWigsMods/packager/blob/master/README.md

- The packager "assumes that tags (Git annotated tags and SVN tags) are named for the version numbers". Use annotated tags (`git tag -a v1.0.0 -m ...`).
- TOC fields `## X-Curse-Project-ID`, `## X-WoWI-ID`, `## X-Wago-ID`. The same values can be given as `-p`, `-w`, `-a`.
- The CurseForge ID is in the "About Project" box on the project page. The Wago ID is on the developer dashboard.
- The README example `## Interface: 11509, 20506, 30405, 38002, 40402, 50504, 120100, 16001` and the line `ForeverOnly.lua [AllowLoadGameType camelot][ExcludeLoadGameType standard, classic]` show that Forever is a known flavor.
- Token links: CurseForge https://authors.curseforge.com/#/settings/api-tokens, Wago https://addons.wago.io/account/apikeys.

## 2. CurseForge and Wago game version for interface 16001

| Site | Value | Source |
|---|---|---|
| CurseForge | Game version name `1.60.1`, version type ID `88568` (Forever). | `release.sh` line 2909 (above). The CurseForge pages of SkyStack (https://www.curseforge.com/wow/addons/skystack), PuzzleMaster (https://www.curseforge.com/wow/addons/puzzlemaster) and Forever Window Mover (https://www.curseforge.com/wow/addons/forever-window-mover/files/9362521) show their files as game version `1.60.1`, flavor "Forever". |
| Wago | `patches.forever = ["1.60.1"]`, `live_patches.supported_forever_patches = "1.60.1"`, `toc_suffixes.forever = ["-Camelot","_Camelot","-Forever","_Forever"]`. | https://addons.wago.io/api/data/game (read on 2026-12-09) |
| Client | TOC 16001. `AllowLoadGameType: forever` is the same as `camelot`. `MyAddon_Forever.toc` is accepted by the client as an alias of `_Camelot`. `WOW_PROJECT_CAMELOT` is 18. Trial accounts cannot send add-on messages. | https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes |

You do not set these values yourself. The packager reads `## Interface: 16001` and does the mapping. Use `args: -g forever` only to force it.

## 3. TOC fields

Minimum TOC for Flappy Flight (`FlappyFlight.toc` at the repo root):

```toc
## Interface: 16001
## Title: Flappy Flight
## Notes: A Flappy Bird style game on flight paths, with guild leaderboards for each route.
## Author: <your name>
## Version: @project-version@
## SavedVariables: FlappyFlightDB
## X-License: MIT
## X-Website: https://github.com/joaobborges/flappy-flight
## X-Curse-Project-ID: <number from the CurseForge "About Project" box>
## X-Wago-ID: <id from https://addons.wago.io/developers>

Libs\ChatThrottleLib\ChatThrottleLib.lua
Core.lua
```

Notes:

- `@project-version@` becomes the tag name on a tag build (packager README, "String replacements"; warcraft.wiki.gg https://warcraft.wiki.gg/wiki/Using_the_BigWigs_Packager_with_GitHub_Actions). A local copy that the packager did not build shows the literal text `@project-version@`.
- Optional, for Forever only: `## AllowLoadGameType: forever` plus `## ExcludeLoadGameType: standard, classic`. The wiki says that the `forever` type is not yet known to the standard 12.1.x and classic clients (https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes). The exclude line keeps the add-on off those clients. The three public Forever add-ons below do not use these lines; they use `## Interface: 16001` only. This is a choice, not a requirement.
- Keep one TOC without a suffix. The packager does not look for `_Forever.toc` (section 1).

## 4. .pkgmeta

Format: YAML in the repo root, spaces only. Directives: `package-as`, `externals`, `ignore`, `plain-copy`, `move-folders`, `manual-changelog`, `enable-toc-creation`, `required-dependencies`, `optional-dependencies`, `embedded-libraries`, and others (packager README; wiki https://github.com/BigWigsMods/packager/wiki/Preparing-the-PackageMeta-File). Files that start with a period (`.github`, `.pkgmeta`, `.gitignore`) are not packaged (comment in the ForeverWindowMover `.pkgmeta`, below).

Minimum for Flappy Flight:

```yaml
package-as: FlappyFlight

externals:
  Libs/ChatThrottleLib:
    url: https://repos.curseforge.com/wow/chatthrottlelib/trunk   # not confirmed, see section 8

ignore:
  - docs
  - research
  - README.md

manual-changelog:
  filename: CHANGELOG.md
  markup-type: markdown
```

- `package-as` must be the TOC file name without `.toc`. The packager looks for `<package-as>.toc` at the root (comment in the ForeverWindowMover `.pkgmeta`).
- If you copy ChatThrottleLib into the repo (decision A5 says it is the only library), you can drop the `externals` block. This is simpler and has no network step during the build.
- `manual-changelog` is optional. Without it the packager writes a changelog from the commits since the previous tag (README, first section).

## 5. Projects, IDs and tokens (one-time setup, by hand)

| Item | Where | Notes |
|---|---|---|
| CurseForge project | Create on CurseForge (author console). | A new project has status "New" until moderators review it. "It must have at least one file to be reviewed." Downloads open when the project and the file are both approved. https://support.curseforge.com/en/support/solutions/articles/9000197905-project-statuses-101 |
| CurseForge project ID | "About Project" box on the project page. | Put in `## X-Curse-Project-ID`. Packager README. |
| CurseForge API token | https://authors.curseforge.com/#/settings/api-tokens (README). CurseForge support links https://www.curseforge.com/account/api-tokens (https://support.curseforge.com/support/solutions/articles/9000197281). | GitHub secret `CF_API_TOKEN`. |
| Wago project + ID | Developer dashboard https://addons.wago.io/developers. "shows it below the name of each addon". | Put in `## X-Wago-ID`. https://docs.wago.io/bigwigs-packager |
| Wago API key | https://addons.wago.io/account/apikeys. Up to 6 keys. Wago shows the key one time only. The key uploads to each addon that you are a member of. | GitHub secret `WAGO_API_TOKEN`. https://docs.wago.io/authentication |
| GitHub token | `secrets.GITHUB_TOKEN`, from Actions. | Set `permissions: contents: write`, or the run fails with "Resource not accessible by integration". Since February 2023 new repositories give a read-only token by default (https://warcraft.wiki.gg/wiki/Using_the_BigWigs_Packager_with_GitHub_Actions). |

Secrets go in GitHub under Settings, Secrets and variables, Actions.

## 6. GitHub Actions workflow (minimum)

`.github/workflows/release.yml`:

```yaml
name: Package and release

on:
  push:
    tags:
      - 'v*'

permissions:
  contents: write

jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - name: Check out
        uses: actions/checkout@v4
        with:
          fetch-depth: 0   # the packager needs the tag history for the version and the changelog

      - name: Package and upload
        uses: BigWigsMods/packager@v2
        env:
          CF_API_TOKEN: ${{ secrets.CF_API_TOKEN }}
          WAGO_API_TOKEN: ${{ secrets.WAGO_API_TOKEN }}
          GITHUB_OAUTH: ${{ secrets.GITHUB_TOKEN }}
```

Sources for each part:

- Tag trigger, `fetch-depth: 0`, `permissions: contents: write`, `BigWigsMods/packager@v2`: packager wiki https://github.com/BigWigsMods/packager/wiki/GitHub-Actions-workflow and warcraft.wiki.gg (above).
- `GITHUB_OAUTH` is the deprecated name but still read (`release.sh` line 510). `GH_API_TOKEN` is the current name (line 508). Either works.
- The wiki pages show `CF_API_KEY` (deprecated). `release.sh` reads `CF_API_TOKEN` first, then `CF_API_KEY` (lines 506-507). Use `CF_API_TOKEN`.
- `actions/checkout`: the wiki and TotalXP60 use `@v7`; ForeverWindowMover uses `@v4`. Both work for this purpose; I did not test either.
- "If you push the initial workflow together with a tag, the workflow won't trigger. Push another tag." (warcraft.wiki.gg page above).

To release: `git tag -a v1.0.0 -m "v1.0.0"` then `git push origin v1.0.0`. Use `v1.0.0-beta1` for a beta file (section 1, release type rule).

Optional extra step, from ForeverWindowMover and revenge: build first with `args: -d` (no upload) and check the zip, then upload. This catches a bad package before a CurseForge file exists, because a CurseForge file cannot be quietly withdrawn.

## 7. How existing Forever add-ons package

| Add-on | Source public? | What they do |
|---|---|---|
| SkyStack (CurseForge ID 1743931) | No. The CurseForge page lists no source or issue link. | Latest file `SkyStack.zip`, game version 1.60.1. https://www.curseforge.com/wow/addons/skystack |
| PuzzleMaster (CurseForge ID 1746061) | No. The CurseForge page lists no source link. | Latest file `PuzzleMaster-1.1.2.zip`, game version 1.60.1. The name pattern looks like packager output, but I cannot confirm how it was built. https://www.curseforge.com/wow/addons/puzzlemaster |
| Forever Window Mover (ID 1737408) | Yes: https://github.com/mreillyorg/ForeverWindowMover (commit e289c8f) | `## Interface: 16001`, `## X-Curse-Project-ID: 1737408`. `.pkgmeta` with `package-as`, `ignore`, `manual-changelog`. Workflow: build with `-d` on branch pushes, publish on `v*` tags with `CF_API_TOKEN`, `GH_API_TOKEN`, `WAGO_API_TOKEN`, `WOWI_API_TOKEN`. File on CurseForge: `ForeverWindowMover-v0.3.4-forever.zip`, 1.60.1. |
| TotalXP60 (ID 1832340) | Yes: https://github.com/TotemByteDev/TotalXP60 (commit 23ce1a2) | The smallest example. `## Interface: 16001`, `## Version: @project-version@`. `.pkgmeta`: `package-as`, `manual-changelog`, `ignore`. Workflow: `v*` tags, `BigWigsMods/packager@v2.7.0` with `args: -g forever`, `CF_API_TOKEN` and `GH_API_TOKEN`. |
| Revenge (ID 1836789) | Yes: https://github.com/weslo/revenge (commit 3ccfc0b) | Two add-on folders, so it uses `move-folders`. Pins the packager to commit `01e8631...` (v2.7.0). Build with `-d`, then the GitHub release, then CurseForge in a separate step. |

None of the three public examples sets `## X-Wago-ID`. So I found no public Forever add-on that uploads to Wago with the packager.

## 8. What I could not confirm

1. **Wago upload of a Forever file in practice.** The Wago API lists `forever: ["1.60.1"]` and the packager sends `supported_forever_patches`, so it should work. I found no public Forever add-on that does it. Test it with a beta tag first.
2. **CurseForge type ID 88568 from CurseForge itself.** The CurseForge versions API needs a token, and this session could not reach it. The ID comes only from `release.sh`. Public Forever files on CurseForge do show version 1.60.1.
3. **CurseForge project creation steps and review time for a new WoW project.** The status page says a new project needs moderator review and one file. I did not find the current create-project steps or a review time.
4. **Wago project creation and review.** The Wago docs do not describe how to create a project or if there is a review.
5. **ChatThrottleLib external URL.** I did not check the repository URL. Copy the library into `Libs/` instead, or check the URL before you use `externals`.
6. **Which CurseForge token page is current.** The README, the CurseForge support article and warcraft.wiki.gg give three different URLs (section 5).
7. I did not run the packager. Nothing here was tested on a real tag.

## 9. Minimum checklist for phase 5

1. Add `FlappyFlight.toc` fields from section 3 (with `@project-version@`).
2. Add `.pkgmeta` from section 4. Add `CHANGELOG.md`.
3. Create the CurseForge project and the Wago project. Put the IDs in the TOC.
4. Make the two API tokens. Add the secrets `CF_API_TOKEN` and `WAGO_API_TOKEN`.
5. Add `.github/workflows/release.yml` from section 6. Push it to `main` before the first tag.
6. Push an annotated beta tag (`v0.1.0-beta1`). Check the GitHub release, the CurseForge file (Forever, 1.60.1) and the Wago file.
7. When CurseForge approves the project and file, guild members can install it from the CurseForge app.
