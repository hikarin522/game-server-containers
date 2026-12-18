package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestPalworldCredentials(t *testing.T) {
	path := filepath.Join(t.TempDir(), "PalWorldSettings.ini")
	for _, tc := range []struct {
		name, options, port string
	}{
		{"default", "RCONEnabled=True", "25575"},
		{"custom", "RCONPort=25580,RCONEnabled=true", "25580"},
		{"disabled", "RCONEnabled=False", ""},
		{"invalid port", "RCONEnabled=True,RCONPort=65536", ""},
		{"missing password", "RCONEnabled=True,AdminPassword=\"\"", ""},
		{"unclosed list", "RCONEnabled=True,Values=(One,Two", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			const settings = "\ufeff[/Script/Pal.PalGameWorldSettings]\r\n" +
				"OptionSettings=(AdminPassword=\"fixture,pw\",ServerName=\"test,AdminPassword=fake\",CrossplayPlatforms=(Steam,Xbox),"
			if err := os.WriteFile(path, []byte(settings+tc.options+")\r\n[Other]\r\nOptionSettings=()\r\n"), 0600); err != nil {
				t.Fatal(err)
			}
			secret, port, err := palworldCredentials(path)
			if tc.port == "" {
				if err == nil || strings.Contains(err.Error(), "fixture") {
					t.Fatal("設定エラーの処理が不正です")
				}
				return
			}
			if err != nil || secret != "fixture,pw" || port != tc.port {
				t.Fatal("INI の RCON 接続設定が一致しません")
			}
		})
	}
}
