// サーバーと同じネットワーク名前空間から 1 コマンドを実行する RCON クライアント。
package main

import (
	"encoding/binary"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

func password(path string) (string, error) {
	if value := os.Getenv("RCON_PASSWORD"); value != "" {
		return value, nil
	}
	// 設定コンテナは毎回新しいパスワードを二重引用符で囲んで書く。
	config, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}
	for _, line := range strings.Split(string(config), "\n") {
		key, value, ok := strings.Cut(line, ":")
		if ok && strings.TrimSpace(key) == "password" {
			value = strings.TrimSpace(value)
			if strings.HasPrefix(value, "\"") {
				value, err = strconv.Unquote(value)
			}
			if err == nil && value != "" {
				return value, nil
			}
			break
		}
	}
	return "", errors.New("RCON のパスワード設定を読み取れません")
}

type packet struct {
	id, kind int32
	body     string
}

func send(w io.Writer, id, kind int32, body string) error {
	b := make([]byte, len(body)+14)
	binary.LittleEndian.PutUint32(b, uint32(len(b)-4))
	binary.LittleEndian.PutUint32(b[4:], uint32(id))
	binary.LittleEndian.PutUint32(b[8:], uint32(kind))
	copy(b[12:], body)
	_, err := w.Write(b)
	return err
}

func receive(r io.Reader) (packet, error) {
	var size uint32
	if err := binary.Read(r, binary.LittleEndian, &size); err != nil {
		return packet{}, err
	}
	if size < 10 || size > 1<<20 {
		return packet{}, errors.New("RCON 応答の長さが不正です")
	}
	b := make([]byte, size)
	if _, err := io.ReadFull(r, b); err != nil {
		return packet{}, err
	}
	if b[size-2] != 0 || b[size-1] != 0 {
		return packet{}, errors.New("RCON 応答の終端が不正です")
	}
	return packet{int32(binary.LittleEndian.Uint32(b)), int32(binary.LittleEndian.Uint32(b[4:])), string(b[8 : size-2])}, nil
}

func command(conn net.Conn, secret, text string, stdout io.Writer) error {
	if err := send(conn, 1, 3, secret); err != nil {
		return err
	}
	auth, err := receive(conn)
	if err != nil {
		return err
	}
	// Source RCON は認証結果の前に空の RESPONSE_VALUE を返すことがある。
	if auth.id == 1 && auth.kind == 0 && auth.body == "" {
		auth, err = receive(conn)
		if err != nil {
			return err
		}
	}
	if auth.id != 1 || auth.kind != 2 {
		return errors.New("RCON 認証に失敗しました")
	}
	if err := send(conn, 2, 2, text); err != nil {
		return err
	}
	var output strings.Builder
	markerSent := false
	for {
		part, err := receive(conn)
		if err != nil {
			return err
		}
		if markerSent && part.id == 3 {
			break
		}
		if part.id != 2 || part.kind != 0 {
			return errors.New("RCON コマンドの応答が不正です")
		}
		output.WriteString(part.body)
		// Minecraft は長い応答を 4096 文字ずつ送る。別 ID の応答で最後の断片を判定する。
		if !markerSent {
			if len(part.body) < 4096 {
				break
			}
			if err := send(conn, 3, 0, ""); err != nil {
				return err
			}
			markerSent = true
		}
	}
	_, err = fmt.Fprintln(stdout, output.String())
	return err
}

func run() error {
	config := flag.String("config", filepath.Join(os.Getenv("HOME"), ".rcon-cli.yaml"), "RCON のパスワード設定ファイル")
	minecraft := flag.String("minecraft-properties", "", "Minecraft の server.properties")
	initialize := flag.String("init-minecraft-properties", "", "Minecraft の RCON 設定を初期化する")
	palworld := flag.String("palworld-ini", "", "Palworld の PalWorldSettings.ini")
	flag.Parse()
	if *initialize != "" {
		if flag.NArg() != 0 || *minecraft != "" || *palworld != "" {
			return errors.New("設定の初期化は単独で実行してください")
		}
		return initMinecraftProperties(*initialize)
	}
	if flag.NArg() == 0 {
		return errors.New("実行する RCON コマンドが必要です")
	}
	var secret, port string
	var err error
	switch {
	case *minecraft != "" && *palworld != "":
		return errors.New("ゲームの設定ファイルを 1 つ指定してください")
	case *minecraft != "":
		secret, port, err = minecraftCredentials(*minecraft)
	case *palworld != "":
		secret, port, err = palworldCredentials(*palworld)
	default:
		secret, err = password(*config)
		port = os.Getenv("RCON_PORT")
		if port == "" {
			port = "25575"
		}
	}
	if err != nil {
		return err
	}
	conn, err := net.DialTimeout("tcp", net.JoinHostPort("127.0.0.1", port), 5*time.Second)
	if err != nil {
		return err
	}
	defer conn.Close()
	if err := conn.SetDeadline(time.Now().Add(30 * time.Second)); err != nil {
		return err
	}
	return command(conn, secret, strings.Join(flag.Args(), " "), os.Stdout)
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
