package main

import (
	"errors"
	"os"
	"strconv"
	"strings"
)

func palworldCredentials(path string) (string, string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return "", "", err
	}
	var inSection bool
	var options string
	for _, line := range strings.Split(strings.TrimPrefix(string(data), "\ufeff"), "\n") {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "[") {
			inSection = strings.EqualFold(line, "[/Script/Pal.PalGameWorldSettings]")
			continue
		}
		key, value, ok := strings.Cut(line, "=")
		if inSection && ok && strings.EqualFold(strings.TrimSpace(key), "OptionSettings") {
			options = strings.TrimSpace(value)
		}
	}
	fields, err := palworldOptionFields(options)
	if err != nil {
		return "", "", err
	}
	var secret, enabled string
	port := "25575"
	for _, field := range fields {
		key, value, ok := strings.Cut(field, "=")
		if !ok {
			continue
		}
		value = strings.TrimSpace(value)
		switch strings.ToLower(strings.TrimSpace(key)) {
		case "adminpassword":
			if strings.HasPrefix(value, "\"") {
				value, err = strconv.Unquote(value)
				if err != nil {
					return "", "", errors.New("AdminPassword の引用符またはエスケープが不正です")
				}
			}
			secret = value
		case "rconenabled":
			enabled = value
		case "rconport":
			port = value
		}
	}
	if !strings.EqualFold(enabled, "True") {
		return "", "", errors.New("PalWorldSettings.ini で RCONEnabled=True を設定してください")
	}
	if secret == "" || strings.ContainsRune(secret, '\x00') {
		return "", "", errors.New("PalWorldSettings.ini に有効な AdminPassword が必要です")
	}
	n, err := strconv.ParseUint(port, 10, 16)
	if err != nil || n == 0 {
		return "", "", errors.New("RCONPort は 1〜65535 で指定してください")
	}
	return secret, strconv.FormatUint(n, 10), nil
}

// 文字列や CrossplayPlatforms=(Steam,Xbox) などの値のカンマを区切りと混同しない。
func palworldOptionFields(options string) ([]string, error) {
	invalid := errors.New("PalWorldSettings.ini の OptionSettings の形式が不正です")
	if !strings.HasPrefix(options, "(") || !strings.HasSuffix(options, ")") {
		return nil, invalid
	}
	body := options[1 : len(options)-1]
	var fields []string
	var depth, start int
	var quoted, escaped bool
	for i, c := range body {
		if escaped {
			escaped = false
			continue
		}
		if quoted && c == '\\' {
			escaped = true
			continue
		}
		if c == '"' {
			quoted = !quoted
			continue
		}
		if quoted {
			continue
		}
		switch c {
		case '(':
			depth++
		case ')':
			depth--
			if depth < 0 {
				return nil, invalid
			}
		case ',':
			if depth == 0 {
				fields = append(fields, body[start:i])
				start = i + 1
			}
		}
	}
	if quoted || depth != 0 {
		return nil, invalid
	}
	return append(fields, body[start:]), nil
}
