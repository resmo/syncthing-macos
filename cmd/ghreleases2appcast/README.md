# ghreleases2appcast

This tool generates the Sparkle `appcast.xml` from the GitHub releases. The
auto-updater built into the application bundle reads this file.

```
go run . -o appcast.xml
```

Run the tests with `go test ./...`.

## Update signing (Sparkle 2)

Releases from `v2.2.0-2` on (see `firstSparkle2Version` in `edsign.go`) ship
Sparkle 2. Sparkle 2 only installs an update whose archive carries a valid
EdDSA signature, so for each of these releases the tool downloads the DMG and
adds `sparkle:edSignature` and `length` to the appcast entry. These releases
also require macOS 13.

The private key comes from the `SPARKLE_ED_PRIVATE_KEY` environment variable:
the base64 seed that Sparkle's `generate_keys -x <file>` exports. Without it
the tool stops with an error instead of publishing unsigned updates. The
matching public key is `SUPublicEDKey` in `syncthing/Info.plist`.

Older releases (Sparkle 1) are listed unchanged. Sparkle 1 clients ignore the
signature and verify updates by their Apple code signature.
