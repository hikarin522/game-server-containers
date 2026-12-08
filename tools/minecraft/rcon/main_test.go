package main

import (
	"bytes"
	"io"
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestSettingsPassword(t *testing.T) {
	t.Setenv("HOME", t.TempDir())
	t.Setenv("RCON_PASSWORD", "")
	if err := os.WriteFile(filepath.Join(os.Getenv("HOME"), ".rcon-cli.yaml"), []byte("password: \"generated-test-value\"\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if got, err := password(filepath.Join(os.Getenv("HOME"), ".rcon-cli.yaml")); err != nil || got != "generated-test-value" {
		t.Fatalf("設定コンテナの認証情報を読み取れない: %v", err)
	}
}

func TestSplitResponse(t *testing.T) {
	server, client := net.Pipe()
	defer client.Close()
	defer server.Close()
	_ = client.SetDeadline(time.Now().Add(5 * time.Second))
	result := make(chan error, 1)
	var output bytes.Buffer
	go func() { result <- command(client, "test", "save-all flush", &output) }()
	expect := func(id, kind int32, body string) {
		t.Helper()
		got, err := receive(server)
		if err != nil || got != (packet{id, kind, body}) {
			t.Fatalf("想定外の要求: %+v %v", got, err)
		}
	}
	expect(1, 3, "test")
	if err := send(server, 1, 2, ""); err != nil {
		t.Fatal(err)
	}
	expect(2, 2, "save-all flush")
	first := strings.Repeat("x", 4096)
	if err := send(server, 2, 0, first); err != nil {
		t.Fatal(err)
	}
	expect(3, 0, "")
	if err := send(server, 2, 0, "Saved the game"); err != nil {
		t.Fatal(err)
	}
	if err := send(server, 3, 0, "Unknown request"); err != nil {
		t.Fatal(err)
	}
	if err := <-result; err != nil || output.String() != first+"Saved the game\n" {
		t.Fatalf("複数パケットの結合に失敗: %v", err)
	}
}

func TestRejectFailedAuth(t *testing.T) {
	server, client := net.Pipe()
	defer client.Close()
	defer server.Close()
	_ = client.SetDeadline(time.Now().Add(5 * time.Second))
	result := make(chan error, 1)
	go func() { result <- command(client, "wrong", "list", io.Discard) }()
	if _, err := receive(server); err != nil {
		t.Fatal(err)
	}
	if err := send(server, -1, 2, ""); err != nil {
		t.Fatal(err)
	}
	if err := <-result; err == nil {
		t.Fatal("誤った認証を受け入れた")
	}
}
