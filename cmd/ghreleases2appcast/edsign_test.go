package main

import (
	"crypto/ed25519"
	"encoding/base64"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestSignEnclosureProducesVerifiableSignature(t *testing.T) {
	archive := []byte("pretend this is a dmg")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Write(archive)
	}))
	defer server.Close()

	seed := make([]byte, ed25519.SeedSize) // all zero: a fixed, known test key
	key, err := parseSigningKey(base64.StdEncoding.EncodeToString(seed) + "\n")
	if err != nil {
		t.Fatal(err)
	}

	enclosure := SparkleEnclosure{URL: server.URL + "/Syncthing.dmg"}
	if err := signEnclosure(&enclosure, key); err != nil {
		t.Fatal(err)
	}

	if enclosure.Length != "21" {
		t.Errorf("length = %q, want 21", enclosure.Length)
	}
	signature, err := base64.StdEncoding.DecodeString(enclosure.SparkleEdSignature)
	if err != nil {
		t.Fatal(err)
	}
	if !ed25519.Verify(key.Public().(ed25519.PublicKey), archive, signature) {
		t.Error("signature does not verify against the archive")
	}
}

func TestSignEnclosureFailsOnHTTPError(t *testing.T) {
	server := httptest.NewServer(http.NotFoundHandler())
	defer server.Close()

	key := ed25519.NewKeyFromSeed(make([]byte, ed25519.SeedSize))
	enclosure := SparkleEnclosure{URL: server.URL}
	if err := signEnclosure(&enclosure, key); err == nil {
		t.Fatal("expected an error for a 404 download")
	}
	if enclosure.SparkleEdSignature != "" {
		t.Error("enclosure must stay unsigned on error")
	}
}

func TestParseSigningKeyRejectsWrongFormat(t *testing.T) {
	for name, input := range map[string]string{
		"empty":       "",
		"not base64":  "%%%",
		"64 byte key": base64.StdEncoding.EncodeToString(make([]byte, 64)),
	} {
		if _, err := parseSigningKey(input); err == nil {
			t.Errorf("%s: expected an error", name)
		}
	}
}

func TestSparkle2ReleasesRequireMacOS13(t *testing.T) {
	for _, tc := range []struct {
		shortVersion, version, wantMinimum string
		wantSparkle2                       bool
	}{
		{"v2.2.0-1", "200200001", "12.0.0", false},
		{"v2.2.0-2", "200200002", "13.0.0", true},
		{"v2.3.0-1", "200300001", "13.0.0", true},
		{"v0.14.48-1", "144801", "12.0.0", false}, // old version scheme
	} {
		item := SparkleItem{Enclosure: SparkleEnclosure{
			SparkleShortVersionString: tc.shortVersion,
			SparkleVersion:            tc.version,
		}}
		sparkleItemCheckCriticalUpdate(&item)

		if got := isSparkle2Release(item); got != tc.wantSparkle2 {
			t.Errorf("%s: isSparkle2Release = %v, want %v", tc.shortVersion, got, tc.wantSparkle2)
		}
		if item.MinimumSystemVersion != tc.wantMinimum {
			t.Errorf("%s: minimum = %s, want %s", tc.shortVersion, item.MinimumSystemVersion, tc.wantMinimum)
		}
	}
}

func TestEnclosureXMLContainsSignature(t *testing.T) {
	s := &Sparkle{Channels: []SparkleChannel{{Items: []SparkleItem{{
		Enclosure: SparkleEnclosure{URL: "u", Length: "3", SparkleEdSignature: "c2ln"},
	}}}}}
	out := s.String()
	for _, want := range []string{`length="3"`, `sparkle:edSignature="c2ln"`} {
		if !strings.Contains(out, want) {
			t.Errorf("appcast XML lacks %s:\n%s", want, out)
		}
	}
}
