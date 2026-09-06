# Lantern 26.09.06.1

**REFERENCE RELEASE — NOT A CUSTOMER RELEASE. NOT SUPPORTED. NOT ANNOUNCED.**

This is a **reference release**. It exists so that Lantern's release trust, package
binding, execution authorization and deployment path can be exercised end to end against
a genuinely signed package. It is not a customer release: it is not supported, not
generally available, not announced, and no install of it is offered to anyone.

The version grammar is `YY.MM.DD.build` and cannot carry a prerelease marker, so this
paragraph and the line above it are where that status is stated — inside the bytes the
release signature covers, rather than only in a publication's own metadata.

## What is true of this release

- It is a signed Lantern release manifest, schema `lantern.release-manifest/2`, which
  verifies offline against the pinned production trust root under
  `lantern.release-verification/1`.
- The application image is bound **by digest**: `ghcr.io/clarkdickens/lantern@sha256:689570b7076919b0033fbb34d0923ea795d3d45e77d54ecb0d5e186f5ce1c66b`. The reference is
  digest-pinned and the registry is not trusted — the signature is.
- The engine and the application image have **separate** software bills of materials and
  **separate** provenance statements, each bound against its own digest.
- The listed components are **the locked build inputs this repository's image build
  consumes**, derived rather than stated: the digest-pinned base images in
  `deploy/container/Dockerfile`, the `package-lock.json` that `npm ci` installs, and the
  whole resolved NuGet graph — direct and transitive — from each published project's
  committed `packages.lock.json`. Build inputs digest:
  `sha256:bb71711d4b1d60d871eb8d6b5084fbd2d199dda762b1651a5ccd624bdb4d2707`.
- The bundle contains exactly the artifacts the manifest binds, and every one of them
  hashes to the digest it is bound to.
- `minimumFromVersion` equals `releaseVersion`: this release has no predecessor, so there
  is no installation it can legitimately upgrade from.

## What is NOT claimed, stated precisely

- **No SLSA level is claimed**, for anything, anywhere.
- **The provenance statements here are bound evidence, not attestations.** Nothing
  establishes build-platform isolation or builder/signer independence. Where a publication
  of this release carries a platform-generated release attestation, that object is
  **metadata about a publication event** — it is not Lantern's build provenance and it is
  not evidence of any SLSA level.
- **The image bill of materials describes locked build inputs, not a built image.** No
  image was read to produce it, base-image contents are represented by their pinned
  digests rather than expanded, and the inputs-versus-evidence comparison is assembly-side
  and CI-side, because a reader holding this bundle has no repository to re-derive from.
- **The image build is not claimed to be digest-reproducible.**
- **The registry is not trusted.** It stores bytes; the signature and the digests in this
  manifest are what make them this release.
- **No support, availability, compliance or security-review promise is made or implied.**

## Changes

- None recorded. This release has no predecessor to describe a change from.