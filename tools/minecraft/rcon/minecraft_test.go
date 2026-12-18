package main

import (
	"bytes"
	"os"
	"path/filepath"
	"testing"
)

func TestMinecraftInitialization(t *testing.T) {
	path := filepath.Join(t.TempDir(), "server.properties")
	if err := initMinecraftProperties(path); err != nil {
		t.Fatal(err)
	}
	secret, port, err := minecraftCredentials(path)
	if err != nil || len(secret) != 64 || port != "25575" {
		t.Fatal("初回 RCON 設定を読み込めません")
	}
	first, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := initMinecraftProperties(path); err != nil {
		t.Fatal(err)
	}
	second, err := os.ReadFile(path)
	if err != nil || !bytes.Equal(first, second) {
		t.Fatal("再初期化で既存設定が変わりました")
	}
}

func TestMinecraftExistingSettings(t *testing.T) {
	path := filepath.Join(t.TempDir(), "server.properties")
	content := []byte("# keep\r\nrcon.port = 25580\r\nrcon.password: literal\\:\\u0024{value}\\\r\n next\r\nmotd=trailing\\")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	if err := initMinecraftProperties(path); err != nil {
		t.Fatal(err)
	}
	secret, port, err := minecraftCredentials(path)
	if err != nil || secret != "literal:${value}next" || port != "25580" {
		t.Fatal("既存のポートまたはエスケープを含むパスワードが変わりました")
	}
	updated, err := os.ReadFile(path)
	if err != nil || !bytes.HasPrefix(updated, content) {
		t.Fatal("既存の設定とコメントが変わりました")
	}
}

func TestMinecraftExplicitDisable(t *testing.T) {
	path := filepath.Join(t.TempDir(), "server.properties")
	content := []byte("enable-rcon=false\nrcon.password=\n")
	if err := os.WriteFile(path, content, 0600); err != nil {
		t.Fatal(err)
	}
	if err := initMinecraftProperties(path); err != nil {
		t.Fatal(err)
	}
	updated, err := os.ReadFile(path)
	if err != nil || !bytes.Equal(updated, content) {
		t.Fatal("明示的に無効な設定が変わりました")
	}
	if _, _, err := minecraftCredentials(path); err == nil {
		t.Fatal("無効な RCON 設定を受け入れました")
	}
}
