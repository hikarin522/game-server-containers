// Linux のゲームプロセスを起動し、停止時にコンソールへ stop を送る。
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"syscall"
	"time"
)

func openConsole(path string) (*os.File, error) {
	if err := syscall.Mkfifo(path, 0600); err != nil && !errors.Is(err, syscall.EEXIST) {
		return nil, err
	}
	// コンテナの再起動で残った FIFO も使える。リンクや通常ファイルは開いた後に書き込まない。
	pipe, err := os.OpenFile(path, os.O_RDWR|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, err
	}
	info, err := pipe.Stat()
	if err != nil {
		pipe.Close()
		return nil, err
	}
	if info.Mode()&os.ModeNamedPipe == 0 || info.Mode().Perm() != 0600 || info.Sys().(*syscall.Stat_t).Uid != uint32(os.Geteuid()) {
		pipe.Close()
		return nil, fmt.Errorf("コンソールには所有者だけが読み書きできる FIFO が必要です: %s", path)
	}
	return pipe, nil
}

func run() (int, error) {
	detached := flag.Bool("detach-stdin", false, "標準入力の転送を無効にする")
	pipePath := flag.String("named-pipe", "", "コンソール入力用の FIFO")
	grace := flag.Duration("stop-duration", 120*time.Second, "stop を送ってから正常終了を待つ時間")
	flag.Parse()
	if flag.NArg() == 0 || *grace <= 0 {
		return 1, errors.New("ゲームの起動コマンドと正の停止待ち時間が必要です")
	}
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGINT, syscall.SIGTERM)
	defer signal.Stop(stop)

	input, writer, err := os.Pipe()
	if err != nil {
		return 1, err
	}
	defer input.Close()
	defer writer.Close()
	if *pipePath != "" {
		console, err := openConsole(*pipePath)
		if err != nil {
			return 1, err
		}
		defer console.Close()
		go io.Copy(writer, console)
	}

	game := exec.Command(flag.Arg(0), flag.Args()[1:]...)
	game.Stdin, game.Stdout, game.Stderr = input, os.Stdout, os.Stderr
	if err := game.Start(); err != nil {
		return 1, err
	}
	input.Close()
	if !*detached {
		go io.Copy(writer, os.Stdin)
	}
	exited := make(chan error, 1)
	go func() { exited <- game.Wait() }()
	select {
	case err = <-exited:
	case <-stop:
		// ゲームが入力を読めない場合でも停止期限を守る。
		go io.WriteString(writer, "stop\n")
		timer := time.NewTimer(*grace)
		defer timer.Stop()
		select {
		case err = <-exited:
		case <-timer.C:
			fmt.Fprintln(os.Stderr, "停止待ち時間を超過したためゲームを強制終了します")
			if e := game.Process.Kill(); e != nil && !errors.Is(e, os.ErrProcessDone) {
				return 1, e
			}
			err = <-exited
		}
	}
	var exit *exec.ExitError
	if errors.As(err, &exit) {
		if status := exit.Sys().(syscall.WaitStatus); status.Signaled() {
			return 128 + int(status.Signal()), nil
		}
		return exit.ExitCode(), nil
	}
	if err != nil {
		return 1, err
	}
	return 0, nil
}

func main() {
	code, err := run()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
	}
	os.Exit(code)
}
