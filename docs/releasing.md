# Releasing the private iOS SDK

The pilot package is distributed from the private
`0bugs-hq/bug-reporter-ios-spm` repository. A release tag is an external
mutation and requires explicit task authorization.

## Version policy

- Use semantic versions without a `v` prefix, for example `0.0.1`.
- During `0.x`, minor versions may introduce public API changes; patch versions
  are compatible fixes for the documented pilot surface.
- Every tag points to a reviewed commit on `main`.
- Never move or recreate a published tag. Correct mistakes with a new version.
- Record ingestion-contract compatibility in the release handoff.

## Release gate

1. Read the root and SDK `AGENTS.md` files plus the root release-coordination
   policy.
2. Record the branch, remote, and dirty baseline.
3. Review all public API, resource, documentation, license, and package-manifest
   changes.
4. Run the simulator test and generic simulator build gates from
   [testing](testing.md).
5. Confirm the repository is private and contains no credential values.
6. Commit and push the reviewed source to `main`.
7. Confirm the remote commit is the intended release commit.
8. Create an annotated semantic version tag and push that exact tag.
9. Resolve the tag from a clean consumer checkout with private-repository
   access.
10. Record the commit, tag, test evidence, contract compatibility, and consumer
    verification in the pilot checklist.

Do not create a GitHub Release, change repository visibility, publish an app,
or rotate project keys unless the same task explicitly authorizes it.

## Private consumer access

Developers must use an authorized GitHub account in Xcode. CI should use a
read-only deploy key or GitHub App scoped to this repository. Do not use or
document a developer's broad personal token.
