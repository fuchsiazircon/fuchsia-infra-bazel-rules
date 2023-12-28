// Copyright 2024 The Fuchsia Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.
package orchestrate

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"go.fuchsia.dev/fuchsia/tools/lib/retry"
	ffx "go.fuchsia.dev/fuchsia/tools/orchestrate/ffx"
)

// FtxRunner uses FFX to run Fuchsia component tests.
type FtxRunner struct {
	ffx          *ffx.Ffx
	deviceConfig *DeviceConfig
	ffxLogProc   *os.Process
}

var (
	ffxDaemonLog  = filepath.Join(os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"), "ffx_daemon.log")
	ffxConfigDump = filepath.Join(os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"), "ffx_config.txt")
	subrunnerLog  = filepath.Join(os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"), "subrunner.log")
	targetLog     = filepath.Join(os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"), "target.log")
	targetSymLog  = filepath.Join(os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"), "target.sybmolized.log")
	summaryPath   = "out/summary.json"
	privKeyPath   = "turquoise/sdk/build_defs/system/id_ed25519"
	pubKeyPath    = "turquoise/sdk/build_defs/system/id_ed25519.pub"
	luciAuthPath  = "turquoise/sdk/ffxluciauth/ffxluciauth"
)

// NewFtxRunner creates a FtxRunner with default dependencies.
func NewFtxRunner(deviceConfig *DeviceConfig) *FtxRunner {
	return &FtxRunner{
		deviceConfig: deviceConfig,
	}
}

func (r *FtxRunner) instantiateFfx(in *RunInput) error {
	wd, err := os.Getwd()
	if err != nil {
		return fmt.Errorf("os.Getwd: %v", err)
	}
	priv, pub := filepath.Join(wd, privKeyPath), filepath.Join(wd, pubKeyPath)
	if err = os.Chmod(priv, 0600); err != nil {
		return fmt.Errorf("os.Chmod: %v", err)
	}
	ffxOpt := &ffx.Option{
		ExePath:    filepath.Join(wd, in.Hardware.FfxPath),
		LogDir:     os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR"),
		PrivateSSH: []string{priv},
		PublicSSH:  []string{pub},
	}
	f, err := ffx.New(ffxOpt)
	if err != nil {
		return fmt.Errorf("ffx.New: %v", err)
	}
	r.ffx = f
	return nil
}

// Run executes tests.
func (r *FtxRunner) Run(in *RunInput, testCmd []string) error {
	if len(in.Hardware.Cipd) > 0 {
		fmt.Println("=== ftxrunner - Downloading CIPD packages (0/6) ===")
		if err := r.cipdEnsure(in); err != nil {
			return fmt.Errorf("cipdEnsure: %v", err)
		}
	}
	fmt.Println("=== ftxrunner - Setting up ffx (1/6) ===")
	if err := r.instantiateFfx(in); err != nil {
		return fmt.Errorf("instantiateFfx: %v", err)
	}
	if err := r.setupFfx(); err != nil {
		return fmt.Errorf("setupFfx: %v", err)
	}
	defer r.stopDaemon()
	fmt.Println("=== ftxrunner - Downloading Product Bundle (2/6) ===")
	productDir, err := r.downloadProductBundle(in)
	if err != nil {
		return fmt.Errorf("downloadProductBundle: %v", err)
	}
	fmt.Println("=== ftxrunner - Flashing Device (3/6) ===")
	if err := r.flashDevice(productDir); err != nil {
		return fmt.Errorf("flashDevice: %v", err)
	}
	fmt.Println("=== ftxrunner - Serving Packages (4/6) ===")
	if err := r.servePackages(in, productDir); err != nil {
		return fmt.Errorf("servePackages: %v", err)
	}
	defer r.stopPackageServer()
	fmt.Println("=== ftxrunner - Reach Device (5/6) ===")
	if err := r.reachDevice(); err != nil {
		return fmt.Errorf("reachDevice: %v", err)
	}
	defer r.stopFtxLog()
	fmt.Println("=== ftxrunner - Test (6/6) ===")
	if err := r.test(testCmd, in); err != nil {
		return fmt.Errorf("test: %v", err)
	}
	return nil
}

/* Step 0 - Downloading CIPD packages. */
func (r *FtxRunner) cipdEnsure(in *RunInput) error {
	wd, err := os.Getwd()
	if err != nil {
		return fmt.Errorf("os.Getwd: %v", err)
	}
	for destPath, cipdSpec := range in.Hardware.Cipd {
		split := strings.SplitN(cipdSpec, ":", 2)
		ensureLine := fmt.Sprintf("%s\t%s\n", split[0], split[1])
		cipdCmd := []string{
			"cipd",
			"ensure",
			"-ensure-file",
			"-",
			"-root",
			filepath.Join(wd, destPath),
			"-service-account-json",
			":gce",
		}
		fmt.Printf("Running command: %+v stdin: %s", cipdCmd, ensureLine)
		cmd := exec.Command(cipdCmd[0], cipdCmd[1:]...)
		cmd.Stdout = os.Stdout
		cmd.Stderr = os.Stderr
		cmd.Stdin = strings.NewReader(ensureLine)
		cmd.Env = os.Environ()
		if err := cmd.Run(); err != nil {
			return fmt.Errorf("cmd.Run: %v", err)
		}
	}
	return nil
}

/* Step 1 - Setting up ffx. */
func (r *FtxRunner) setupFfx() error {
	cmds := [][]string{
		{"config", "set", "log.level", "Debug"},
		{"config", "set", "test.experimental_json_input", "true"},
		{"config", "set", "fastboot.flash.timeout_rate", "4"},
		{"config", "set", "discovery.mdns.enabled", "false"},
		{"config", "set", "fastboot.usb.disabled", "true"},
		{"config", "set", "proactive_log.enabled", "false"},
		{"config", "set", "daemon.autostart", "false"},
		{"config", "set", "overnet.cso", "only"},
		{"config", "set", "ffx-repo-add", "true"},
	}
	for _, cmd := range cmds {
		if out, err := r.ffx.RunCmdSync(cmd...); err != nil {
			return fmt.Errorf("ffx setup %v: %v out: %v", cmd, err, out)
		}
	}
	if err := r.dumpFfxConfig(); err != nil {
		return fmt.Errorf("dumpFfxConfig: %v", err)
	}
	if err := r.daemonStart(); err != nil {
		return fmt.Errorf("ffx daemon start: %v", err)
	}
	if err := r.ffx.WaitForDaemon(context.Background()); err != nil {
		return fmt.Errorf("ffx daemon wait: %v", err)
	}
	return nil
}

func (r *FtxRunner) dumpFfxConfig() error {
	logFile, err := os.Create(ffxConfigDump)
	if err != nil {
		return fmt.Errorf("os.Create: %v", err)
	}
	cmd := r.ffx.Cmd("config", "get")
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	return cmd.Run()
}

func (r *FtxRunner) daemonStart() error {
	logFile, err := os.Create(ffxDaemonLog)
	if err != nil {
		return fmt.Errorf("os.Create: %v", err)
	}
	wd, err := os.Getwd()
	if err != nil {
		return fmt.Errorf("os.Getwd: %v", err)
	}
	cmd := r.ffx.Cmd("daemon", "start")
	sshDir := filepath.Join(wd, "openssh-portable", "bin")
	cmd.Env = appendPath(cmd.Env, sshDir)
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	return cmd.Start()
}

func appendPath(environ []string, dirs ...string) []string {
	result := []string{}
	for _, e := range environ {
		if strings.HasPrefix(e, "PATH=") {
			result = append(result, fmt.Sprintf("%s:%s", e, strings.Join(dirs, ":")))
		} else {
			result = append(result, e)
		}
	}
	return result
}

/* Step 2 - Downloading product bundle. */
func (r *FtxRunner) downloadProductBundle(in *RunInput) (string, error) {
	wd, err := os.Getwd()
	if err != nil {
		return "", fmt.Errorf("os.Getwd: %v", err)
	}
	dir := filepath.Join(wd, "ffx-product-bundle")
	_, err = r.ffx.RunCmdSync("product", "download", in.Hardware.TransferURL, dir, "--auth", luciAuthPath)
	if err != nil {
		return "", fmt.Errorf("ffx product download: %v", err)
	}
	return dir, nil
}

/* Step 3 - Flashing device. */
func (r *FtxRunner) flashDevice(productDir string) error {
	if err := r.ffx.Flash(r.deviceConfig.FastbootSerial, productDir, pubKeyPath); err != nil {
		return fmt.Errorf("ffx flash: %v", err)
	}
	return nil
}

/* Step 4 - Serving packages. */
func (r *FtxRunner) servePackages(in *RunInput, productDir string) error {
	if out, err := r.ffx.RunCmdSync("repository", "add-from-pm", productDir); err != nil {
		return fmt.Errorf("ffx repository add-from-pm: %v out: %v", err, out)
	}
	for _, far := range in.Hardware.PackageArchives {
		if out, err := r.ffx.RunCmdSync("repository", "publish", productDir, "--package-archive", far); err != nil {
			return fmt.Errorf("ffx repository publish %v: %v out: %v", far, err, out)
		}
	}
	for _, buildID := range in.Hardware.BuildIds {
		if out, err := r.ffx.RunCmdSync("debug", "symbol-index", "add", buildID); err != nil {
			return fmt.Errorf("ffx debug symbol-index add %v: %v out: %v", buildID, err, out)
		}
	}
	if err := r.serveAndWait(); err != nil {
		return fmt.Errorf("serveAndWait: %v", err)
	}
	if _, err := r.ffx.RunCmdSync("repository", "list"); err != nil {
		return fmt.Errorf("ffx repository list: %v", err)
	}
	return nil
}

func (r *FtxRunner) serveAndWait() error {
	port := os.Getenv("FUCHSIA_PACKAGE_SERVER_PORT")
	if port == "" {
		port = "8083"
	}
	addr := fmt.Sprintf("[::]:%s", port)
	if _, err := r.ffx.RunCmdAsync("repository", "server", "start", "--address", addr); err != nil {
		return fmt.Errorf("ffx repository server start: %v", err)
	}
	retryStrategy := retry.WithMaxAttempts(
		retry.NewConstantBackoff(500*time.Millisecond),
		5)
	return retry.Retry(context.Background(), retryStrategy, func() error {
		req, err := http.NewRequest("GET", fmt.Sprintf("http://localhost:%s", port), nil)
		if err != nil {
			return fmt.Errorf("http.NewRequest: %v", err)
		}
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			return fmt.Errorf("http.DefaultClient.Do: %v", err)
		}
		// Check the response status code
		if resp.StatusCode != 200 {
			return fmt.Errorf("resp.StatusCode: got %v, want 200", resp.StatusCode)
		}
		return nil
	}, nil)
}

/* Step 5 - Reach Device */
func (r *FtxRunner) reachDevice() error {
	addr := r.deviceConfig.Network.IPv4
	if _, err := r.ffx.RunCmdSync("target", "add", addr, "--nowait"); err != nil {
		return fmt.Errorf("ffx target add: %v", err)
	}
	if _, err := r.ffx.RunCmdSync("target", "wait"); err != nil {
		return fmt.Errorf("ffx target wait: %v", err)
	}
	if _, err := r.ffx.RunCmdSync("target", "list"); err != nil {
		return fmt.Errorf("ffx target list: %v", err)
	}
	if err := r.dumpFfxLog(); err != nil {
		return fmt.Errorf("dumpFfxLog: %v", err)
	}
	if out, err := r.ffx.RunCmdSync(
		"target",
		"repository",
		"register",
		"--repository",
		"devhost",
		"--alias",
		"fuchsia.com",
		"--alias",
		"chromium.org"); err != nil {
		return fmt.Errorf("ffx target repository register: %v out: %v", err, out)
	}
	return nil
}

func (r *FtxRunner) dumpFfxLog() error {
	logFile, err := os.Create(targetLog)
	if err != nil {
		return fmt.Errorf("os.Create: %v", err)
	}
	defer func() {
		if err := logFile.Close(); err != nil {
			fmt.Printf("logFile.Close: %v", err)
		}
	}()
	cmd := r.ffx.Cmd("log", "--raw")
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("cmd.Start: %v", err)
	}
	r.ffxLogProc = cmd.Process
	return nil
}

/* Step 6 - Test */
func (r *FtxRunner) test(testCmd []string, in *RunInput) error {
	wd, err := os.Getwd()
	if err != nil {
		return fmt.Errorf("os.Getwd: %v", err)
	}
	logFile, err := os.Create(subrunnerLog)
	if err != nil {
		return fmt.Errorf("os.Create: %v", err)
	}
	defer func() {
		if err := logFile.Close(); err != nil {
			fmt.Printf("logFile.Close: %v\n", err)
		}
	}()
	// Setup a pipe so we can write to stdout and to a file.
	pipeIn, pipeOut := io.Pipe()
	defer func() {
		if err := pipeIn.Close(); err != nil {
			fmt.Printf("pipeIn.Close: %v\n", err)
		}
		if err := pipeOut.Close(); err != nil {
			fmt.Printf("pipeOut.Close: %v\n", err)
		}
	}()
	go func() {
		if _, err := io.Copy(logFile, io.TeeReader(pipeIn, os.Stdout)); err != nil {
			fmt.Printf("pipeIn io.copy: %v\n", err)
		}
	}()
	cmd := r.ffx.Cmd(testCmd[1:]...)
	cmd.Stdout = pipeOut
	cmd.Stderr = pipeOut
	// Finds ffx in PATH to allow downstream calls to "ffx" without having to leak the full path.
	ffxDir := filepath.Dir(filepath.Join(wd, in.Hardware.FfxPath))
	if err := os.Setenv("PATH", fmt.Sprintf("%s:%s", ffxDir, os.Getenv("PATH"))); err != nil {
		return fmt.Errorf("os.Setenv: %v", err)
	}
	cmd.Path, err = exec.LookPath(testCmd[0])
	if err != nil {
		return fmt.Errorf("exec.LookPath: %v", err)
	}
	sshDir := filepath.Join(wd, "openssh-portable", "bin")
	cmd.Env = appendPath(cmd.Env, sshDir, ffxDir)
	cmd.Args[0] = cmd.Path
	fmt.Printf("Running test: %+v\n", cmd.Args)
	err = cmd.Run()
	fmt.Printf("Pausing 10 seconds for log flush...\n")
	time.Sleep(10 * time.Second)
	if _, err := r.ffx.RunCmdSync("target", "snapshot", "-d", os.Getenv("TEST_UNDECLARED_OUTPUTS_DIR")); err != nil {
		fmt.Printf("target snapshot: %v\n", err)
	}
	if err = r.writeTestSummary(err); err != nil {
		return fmt.Errorf("writeTestSummary: %v", err)
	}
	return nil
}

// testSummary determines the data for out/summary.json
type testSummary struct {
	Success bool `json:"success"`
}

func (r *FtxRunner) writeTestSummary(testErr error) error {
	if testErr != nil {
		fmt.Printf("Tests failed: %v\n", testErr)
	}
	summary := &testSummary{
		Success: testErr == nil,
	}
	if err := os.MkdirAll(filepath.Dir(summaryPath), 0755); err != nil {
		return fmt.Errorf("os.MkdirAll: %v", err)
	}
	if err := writeJSON(summaryPath, summary); err != nil {
		return fmt.Errorf("writeJSON: %v", err)
	}
	return nil
}

func writeJSON(filename string, data any) error {
	rawData, err := json.MarshalIndent(data, "", "  ")
	if err != nil {
		return fmt.Errorf("json.MarshalIndent: %v", err)
	}
	if err = os.WriteFile(filename, rawData, 0644); err != nil {
		return fmt.Errorf("os.WriteFile: %v", err)
	}
	return nil
}

/* Cleanup */
func (r *FtxRunner) stopPackageServer() {
	_, err := r.ffx.RunCmdSync("repository", "server", "stop")
	if err != nil {
		fmt.Printf("ffx repository server stop: %v", err)
	}
}

func (r *FtxRunner) stopDaemon() {
	if _, err := r.ffx.RunCmdSync("daemon", "stop", "--no-wait"); err != nil {
		fmt.Printf("ffx daemon stop: %v", err)
	}
}

func (r *FtxRunner) stopFtxLog() {
	if r.ffxLogProc == nil {
		return
	}
	if err := r.ffxLogProc.Kill(); err != nil {
		fmt.Printf("ffxLogProc.Kill: %v\n", err)
	}
	// Symbolize logs
	if err := r.Symbolize(targetLog, targetSymLog); err != nil {
		fmt.Printf("Symbolize: %v\n", err)
	}
}

// Symbolize uses ffx to symbolize the log output.
func (r *FtxRunner) Symbolize(input, output string) error {
	logFile, err := os.Open(input)
	if err != nil {
		return fmt.Errorf("os.Open(%q): %v", input, err)
	}
	defer func() {
		if err := logFile.Close(); err != nil {
			fmt.Printf("logFile.Close: %v\n", err)
		}
	}()
	sybolizedFile, err := os.Create(output)
	if err != nil {
		return fmt.Errorf("os.Create(%q): %v", output, err)
	}
	defer func() {
		if err := sybolizedFile.Close(); err != nil {
			fmt.Printf("sybolizedFile.Close: %v\n", err)
		}
	}()
	cmd := r.ffx.Cmd("debug", "symbolize")
	cmd.Stdin = logFile
	cmd.Stdout = sybolizedFile
	cmd.Stderr = sybolizedFile
	return cmd.Run()
}
