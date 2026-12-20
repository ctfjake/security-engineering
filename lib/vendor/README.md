# Vendored code

Written by `dev/update-mermaid`. Do not edit these files by hand: run
`dev/update-mermaid <version>` and review the diff.

## Mermaid

`scripts/md2html` inlines `mermaid.min.js` into `report.html` to draw the
diagrams that reports write in mermaid code blocks. The page allows only that
script and md2html's small start-up script, by their SHA-256 hashes, in its
Content-Security-Policy.

| | |
|---|---|
| Package | `mermaid` on npm |
| Version | 11.17.2 |
| Source | https://registry.npmjs.org/mermaid/-/mermaid-11.17.2.tgz |
| Tarball integrity (npm dist.integrity) | `sha512-V6K3C8EBdEsPFZXSKMJe6ppQOENxuHARr9GvHX4hh47lAbhMRD9qf4oEK7LoaRQxULMa80/qt5gHO73aCleBBg==` |
| File | `mermaid.min.js` from `package/dist/mermaid.min.js`, 3572661 bytes |
| SHA-256 | `581ed7d74bd9048d0e3a91363927d72ef22942d7722546b27f7cc29e35390eb8` |
| SHA-512 | `bd51aa106f9fbd96409b0035d4b1b568b36e5d09eb6aa64f5642f5ef3bf5ff4a83b409a83e5ef485723aa19648e082f9ecb8237ab4ed7820a94ecd6928858b9b` |
| CSP hash | `'sha256-WB7X10vZBI0OOpE2OSfXLvIpQtdyJUayf3zCnjU5Drg='` |
| License | MIT, text in `LICENSE-mermaid.txt` (from `package/LICENSE`) |

The tarball was checked against the registry's integrity value before the
file was extracted.
