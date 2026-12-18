package main

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/magiconair/properties"
)

func parseMinecraftProperties(data []byte) (*properties.Properties, error) {
	// Java の Properties と同じく、パスワード内の ${...} は展開しない。
	loader := properties.Loader{Encoding: properties.UTF8, DisableExpansion: true}
	// 末尾の改行がないファイルでも、最後の継続行を Java と同じように閉じる。
	lines := bytes.ReplaceAll(data, []byte("\r\n"), []byte("\n"))
	lines = bytes.ReplaceAll(lines, []byte("\r"), []byte("\n"))
	settings, err := loader.LoadBytes(append(lines, '\n', '\n'))
	if err != nil {
		// パーサーのエラーには設定値が含まれることがある。
		return nil, errors.New("server.properties を解析できません")
	}
	return settings, nil
}

func minecraftPort(settings *properties.Properties) (string, error) {
	port := settings.GetString("rcon.port", "25575")
	number, err := strconv.Atoi(port)
	if err != nil || number < 1 || number > 65535 {
		return "", errors.New("rcon.port は 1～65535 の整数で指定してください")
	}
	return strconv.Itoa(number), nil
}

func minecraftCredentials(path string) (string, string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return "", "", err
	}
	settings, err := parseMinecraftProperties(data)
	if err != nil {
		return "", "", err
	}
	if !strings.EqualFold(settings.GetString("enable-rcon", ""), "true") {
		return "", "", errors.New("server.properties で RCON が有効になっていません")
	}
	secret := settings.GetString("rcon.password", "")
	if secret == "" {
		return "", "", errors.New("rcon.password が空です")
	}
	port, err := minecraftPort(settings)
	return secret, port, err
}

func initMinecraftProperties(path string) error {
	data, err := os.ReadFile(path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	settings, err := parseMinecraftProperties(data)
	if err != nil {
		return err
	}
	enabled, present := settings.Get("enable-rcon")
	if present && !strings.EqualFold(enabled, "true") {
		return nil
	}
	if _, err := minecraftPort(settings); err != nil {
		return err
	}
	var updates []string
	if !present {
		updates = append(updates, "enable-rcon=true")
	}
	if settings.GetString("rcon.password", "") == "" {
		var random [32]byte
		if _, err := rand.Read(random[:]); err != nil {
			return err
		}
		updates = append(updates, "rcon.password="+hex.EncodeToString(random[:]))
	}
	if len(updates) == 0 {
		return nil
	}
	// 既存のコメントやゲーム設定は元のまま残す。末尾が継続行でも設定を分離する。
	if len(data) != 0 {
		data = append(data, '\n', '\n')
	}
	data = append(data, strings.Join(updates, "\n")+"\n"...)
	file, err := os.CreateTemp(filepath.Dir(path), ".rcon-*.tmp")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())
	if _, err := file.Write(data); err != nil {
		file.Close()
		return err
	}
	if err := file.Close(); err != nil {
		return err
	}
	return os.Rename(file.Name(), path)
}
