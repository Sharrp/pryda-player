# Public release review

Reviewed December 1, 2026. The GitHub repository remains private.

## Private data and credentials

The local scan covered all reachable Git refs: 52 commits and 261 unique file
blobs before cleanup, including older versions of tracked files. Pattern checks
looked for private keys, common provider tokens, quoted credential assignments,
personal filesystem paths, and email addresses. No matching credentials or
private paths were found. This was a pattern-based review, not a guarantee that
every possible secret format would be detected.

No audio, signing certificates, provisioning profiles, playback-state files,
listening databases, or analysis caches were found in the tracked history.
The checked-in MCP/agent configuration contains commands and permissions, not
credentials. Screenshots were visually reviewed; they reveal library titles and
track counts but no account details or private folder paths. Examined image
metadata contained no GPS coordinates or personal author fields; the current
screenshots retain capture timestamps.

Original Git author/committer records expose a personal name and email address.
The prepared history uses `Sharrp <Sharrp@users.noreply.github.com>` throughout.
The Apple development team ID and bundle identifier remain in project settings.
They are identifiers, not signing credentials. Changing them is optional for
privacy, not necessary to revoke access.

Ignore rules now cover local media, analysis output, environment secrets, and
common signing/key files. Ignore rules do not remove previously committed data.

## Copyright, branding, and licenses

The original six concert/promotional reference images had no documented
redistribution permission, and the owner confirmed permission was absent or
uncertain. They are removed from the prepared history. Original icon artwork and
every derived icon PNG are also removed from that history. A new geometric
waveform icon is generated entirely from the included Python script.

Original project work is licensed under MIT. External prototype dependencies and
platform assets are described in `THIRD_PARTY_NOTICES.md`; no third-party Swift
packages or library source are vendored. No music is distributed by the repo.

The README now identifies the app as an unofficial fan project and states that
users must supply audio and covers they have the right to use. Artist/label
names are still used, and the app is still called Pryda Player. A disclaimer does
not establish trademark clearance. No jurisdiction-specific trademark search,
legal opinion on the app name, or independent authorship review of every line
of code has been performed. Permission to publish software does not establish
permission to distribute someone else's recordings or artwork.

## GitHub and history cleanup

Read-only GitHub checks found one branch (`main`), no tags, no pull requests,
no releases, and no Actions artifacts. The remote has no license yet; the new
license exists locally pending publication. Issues, discussions, wiki content,
external clones, and GitHub's retained objects/caches are outside this file audit.

A private bundle of the original refs, a patch of the pre-existing Swift edits,
and copies of the removed artwork were saved outside the repository. A private
scratch copy contains the rewritten branch for verification. No new GitHub repo
was created. No history replacement, force-push, or visibility change has been
performed on the existing repo.

Before making the repo public, apply the verified rewritten branch to the
existing repository and force-push only `main` with an explicit lease against
the audited remote tip. Keep backup/original/Codex refs private; do not mirror-push
them. Set the local Git identity to the no-reply address before future commits.
Verify the remote branch, its author/committer metadata, and reachable files
again. Other clones must resync to the rewritten history rather than merge the
old history back in.

Removing content from branch history does not promise that GitHub's old commit
URLs or retained objects disappear. If the old email or artwork remains
accessible, follow GitHub's cleanup process and contact Support as appropriate
before changing visibility. The audit supports publishing the sanitized source;
it does not certify that the project has no possible legal issues.

## References

- [MIT license terms](https://choosealicense.com/licenses/mit/)
- [U.S. Copyright Office: obtaining permission](https://www.copyright.gov/circs/circ16a.pdf)
- [USPTO: likelihood of confusion](https://www.uspto.gov/trademarks/search/likelihood-confusion)
- [GitHub: removing sensitive data and history-rewrite limitations](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)
