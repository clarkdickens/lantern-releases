# Lantern releases

This repository holds Lantern's signed release bundles and the protected workflow that produces a
release signature. It holds no Lantern source code.

## What is here

| | |
|---|---|
| `.github/workflows/release-signing.yml` | The protected-environment signing workflow. It verifies unsigned release material on its own bytes, checks its own OIDC subject, and asks one named Azure Key Vault key to sign one digest. It publishes nothing. |
| `.github/workflows/release-key-nonce-proof.yml` | The manually dispatched nonce proof. It takes no inputs, checks nothing out, and asks the same key to sign **one random 32-byte nonce** so the protected environment, the federated credential and the key-scoped authority can be proven to work without a release existing. OpenSSL verifies the result, a one-bit mutation is required to fail the same verification, and the run publishes only non-secret evidence. |
| `reviewed-actions.tsv` | The review of every GitHub Action those workflows run, and the runtime each one's own metadata declares. |

Neither workflow publishes anything. The nonce proof does not populate the trust root either: the
public key it prints is evidence, and pinning one is a separate act.

## How a Lantern release is verified

A Lantern release bundle carries a **signed, versioned manifest**. The public key that manifest is
verified against is **pinned inside the Lantern binary you already verified** — it is not fetched
from here, from a feed, from a registry or from anywhere else, and no flag, environment variable,
configuration key or path can change it. Verification is offline and does not contact this
repository, GitHub, Azure or any other service.

**This repository is not a trust root.** It is a place bytes are stored. If the bytes were altered,
verification against the pinned key would fail, which is the property the whole model rests on.

## What is deliberately not claimed

- **No SLSA level**, for anything, anywhere.
- Lantern's own SBOM and provenance documents are **bound evidence, not attestations**. Where GitHub
  generates a release attestation of its own, that object is platform-generated metadata about a
  publication event — it is not a build attestation, it is not Lantern's provenance, and it
  establishes no SLSA level.
- The SBOM describes **the locked build inputs** the image build consumes, not a scan of the built
  image.
- The image build is **not claimed to be digest-reproducible**.
- **The registry is not trusted.** The signature is.
- Repeat ECDSA signing is **not byte-deterministic**. What is reproducible is the *unsigned* release
  material and its digest-to-sign.

## Support

None is offered here. This repository is a distribution point, not a support channel.
