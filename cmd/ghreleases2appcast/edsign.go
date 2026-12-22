package main

import (
	"crypto/ed25519"
	"encoding/base64"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"
)

// firstSparkle2Version is the CFBundleVersion of the first release that ships
// Sparkle 2 (v2.2.0-2). From this release on the app requires macOS 13 and
// only installs updates that carry a valid EdDSA signature.
const firstSparkle2Version = 200200002

// signingKeyEnv names the environment variable holding the private EdDSA key.
const signingKeyEnv = "SPARKLE_ED_PRIVATE_KEY"

// downloadClient fetches update archives for signing. The timeout keeps a
// stalled download from hanging the appcast job forever.
var downloadClient = &http.Client{Timeout: 10 * time.Minute}

// isSparkle2Release reports whether the item was built with Sparkle 2 and
// therefore needs a signature and macOS 13.
func isSparkle2Release(item SparkleItem) bool {
	v, err := strconv.ParseUint(item.Enclosure.SparkleVersion, 10, 64)
	return err == nil && v >= firstSparkle2Version
}

// parseSigningKey decodes the key that Sparkle's `generate_keys -x <file>`
// exports: the base64 encoded 32 byte ed25519 seed.
func parseSigningKey(encoded string) (ed25519.PrivateKey, error) {
	seed, err := base64.StdEncoding.DecodeString(strings.TrimSpace(encoded))
	if err != nil {
		return nil, fmt.Errorf("decoding %s: %w", signingKeyEnv, err)
	}
	if len(seed) != ed25519.SeedSize {
		return nil, fmt.Errorf("%s must be a %d byte ed25519 seed as exported by `generate_keys -x`, got %d bytes",
			signingKeyEnv, ed25519.SeedSize, len(seed))
	}
	return ed25519.NewKeyFromSeed(seed), nil
}

// signEnclosure downloads the update archive and fills in the length and the
// EdDSA signature that Sparkle 2 checks before installing the update.
func signEnclosure(enclosure *SparkleEnclosure, key ed25519.PrivateKey) error {
	resp, err := downloadClient.Get(enclosure.URL)
	if err != nil {
		return fmt.Errorf("downloading %s: %w", enclosure.URL, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("downloading %s: %s", enclosure.URL, resp.Status)
	}
	archive, err := io.ReadAll(resp.Body)
	if err != nil {
		return fmt.Errorf("downloading %s: %w", enclosure.URL, err)
	}

	enclosure.Length = strconv.Itoa(len(archive))
	enclosure.SparkleEdSignature = base64.StdEncoding.EncodeToString(ed25519.Sign(key, archive))
	return nil
}
