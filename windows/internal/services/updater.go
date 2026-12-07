package services

import (
	"archive/zip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"time"

	"unimail-windows/internal/models"
)

const AppcastURL = "https://unimail.51clb.com/appcast.json"

var (
	reStrictSemver   = regexp.MustCompile(`^\d+\.\d+\.\d+$`)
	reSHA256Hex      = regexp.MustCompile(`^[0-9a-f]{64}$`)
	reSafeUpdateFile = regexp.MustCompile(`^[A-Za-z0-9._-]+$`)
	trustedUpdateHosts = map[string]bool{
		"unimail.51clb.com":                   true,
		"github.com":                          true,
		"objects.githubusercontent.com":       true,
		"release-assets.githubusercontent.com": true,
	}
)

// ValidateUpdateURL enforces HTTPS and the trusted release host allowlist.
func ValidateUpdateURL(rawURL string) error {
	trimmed := strings.TrimSpace(rawURL)
	if trimmed == "" {
		return fmt.Errorf("更新下载地址不能为空")
	}
	u, err := url.Parse(trimmed)
	if err != nil {
		return fmt.Errorf("无效的更新下载地址: %w", err)
	}
	if !strings.EqualFold(u.Scheme, "https") {
		return fmt.Errorf("更新下载地址必须使用 HTTPS 协议")
	}
	if u.User != nil {
		return fmt.Errorf("更新下载地址不允许包含用户信息")
	}
	host := strings.ToLower(strings.TrimSpace(u.Hostname()))
	if !trustedUpdateHosts[host] {
		return fmt.Errorf("拒绝从不受信任的域名下载更新: %s", host)
	}
	return nil
}

// ValidateUpdateVersion enforces strict major.minor.patch semver before constructing file paths.
func ValidateUpdateVersion(version string) error {
	if !reStrictSemver.MatchString(strings.TrimSpace(version)) {
		return fmt.Errorf("无效的更新版本号格式: %q", version)
	}
	return nil
}

func validateBatchPath(p string) error {
	if strings.TrimSpace(p) == "" {
		return fmt.Errorf("更新路径不能为空")
	}
	if strings.ContainsAny(p, "&|<>%^\"\r\n") {
		return fmt.Errorf("更新路径包含不安全的批处理字符，已中止替换")
	}
	return nil
}

type UpdateRelease struct {
	Version        string `json:"version"`
	Build          int    `json:"build"`
	PubDate        string `json:"pubDate"`
	MinOS          string `json:"minOS"`
	DownloadURL    string `json:"downloadUrl"`
	PortableURL    string `json:"portableUrl,omitempty"`
	SHA256         string `json:"sha256,omitempty"`
	PortableSHA256 string `json:"portableSha256,omitempty"`
	Notes          string `json:"notes,omitempty"`
}

type appcastEnvelope struct {
	Version     string         `json:"version"`
	Build       int            `json:"build"`
	PubDate     string         `json:"pubDate"`
	DownloadURL string         `json:"downloadUrl"`
	SHA256      string         `json:"sha256"`
	Notes       string         `json:"notes"`
	Windows     *UpdateRelease `json:"windows"`
}

type UpdateCheckResult struct {
	HasUpdate      bool           `json:"hasUpdate"`
	CurrentVersion string         `json:"currentVersion"`
	CurrentBuild   int            `json:"currentBuild"`
	Release        *UpdateRelease `json:"release,omitempty"`
	Message        string         `json:"message"`
	ReadyToRestart bool           `json:"readyToRestart"`
}

func CheckForUpdates(ctx context.Context) (UpdateCheckResult, error) {
	res := UpdateCheckResult{
		CurrentVersion: models.AppVersion,
		CurrentBuild:   models.AppBuild,
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, AppcastURL, nil)
	if err != nil {
		return res, err
	}
	req.Header.Set("Cache-Control", "no-cache")
	client := &http.Client{Timeout: 12 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return res, fmt.Errorf("检查更新失败: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return res, fmt.Errorf("更新服务器返回状态 %d", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 512*1024))
	if err != nil {
		return res, err
	}
	var env appcastEnvelope
	if err := json.Unmarshal(body, &env); err != nil {
		return res, fmt.Errorf("解析更新清单失败: %w", err)
	}
	rel := env.Windows
	if rel == nil {
		res.Message = fmt.Sprintf("当前已是最新版本（v%s Build %d）", models.AppVersion, models.AppBuild)
		return res, nil
	}
	if IsNewerVersion(rel.Version, rel.Build, models.AppVersion, models.AppBuild) {
		res.HasUpdate = true
		res.Release = rel
		res.Message = fmt.Sprintf("发现新版本 UniMail v%s (Build %d)", rel.Version, rel.Build)
		return res, nil
	}
	res.Message = fmt.Sprintf("当前已是最新版本（v%s Build %d）", models.AppVersion, models.AppBuild)
	return res, nil
}

func IsNewerVersion(remoteVer string, remoteBuild int, curVer string, curBuild int) bool {
	rParts := strings.Split(strings.TrimPrefix(strings.TrimSpace(remoteVer), "v"), ".")
	cParts := strings.Split(strings.TrimPrefix(strings.TrimSpace(curVer), "v"), ".")
	n := len(rParts)
	if len(cParts) > n {
		n = len(cParts)
	}
	for i := 0; i < n; i++ {
		var rv, cv int
		if i < len(rParts) {
			rv, _ = strconv.Atoi(rParts[i])
		}
		if i < len(cParts) {
			cv, _ = strconv.Atoi(cParts[i])
		}
		if rv != cv {
			return rv > cv
		}
	}
	return remoteBuild > curBuild
}

// isInstalledCopy reports whether the running UniMail.exe lives in an NSIS-installed directory.
func isInstalledCopy() bool {
	exe, err := os.Executable()
	if err != nil {
		return true
	}
	uninst := filepath.Join(filepath.Dir(exe), "Uninstall.exe")
	_, statErr := os.Stat(uninst)
	return statErr == nil
}

func fileSHA256(path string) string {
	f, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return ""
	}
	return hex.EncodeToString(h.Sum(nil))
}

type UpdateProgress struct {
	Version         string `json:"version"`
	Stage           string `json:"stage"` // downloading | verifying | extracting | ready | error
	Percent         int    `json:"percent"`
	BytesDownloaded int64  `json:"bytesDownloaded"`
	TotalBytes      int64  `json:"totalBytes"`
	Message         string `json:"message,omitempty"`
}

type progressReader struct {
	r          io.Reader
	total      int64
	downloaded int64
	lastEmit   time.Time
	lastPct    int
	onProgress func(downloaded, total int64)
}

func (pr *progressReader) Read(p []byte) (int, error) {
	n, err := pr.r.Read(p)
	if n > 0 {
		pr.downloaded += int64(n)
		if pr.onProgress != nil {
			now := time.Now()
			pct := 0
			if pr.total > 0 {
				pct = int((pr.downloaded * 100) / pr.total)
			}
			if now.Sub(pr.lastEmit) >= 80*time.Millisecond || pct != pr.lastPct || err == io.EOF {
				pr.lastEmit = now
				pr.lastPct = pct
				pr.onProgress(pr.downloaded, pr.total)
			}
		}
	}
	return n, err
}

func downloadFileWithSHA256(ctx context.Context, rawURL, destPath, expectedSHA256 string, onProgress func(downloaded, total int64)) error {
	if err := ValidateUpdateURL(rawURL); err != nil {
		return err
	}
	expected := strings.ToLower(strings.TrimSpace(expectedSHA256))
	if expected == "" || !reSHA256Hex.MatchString(expected) {
		return fmt.Errorf("更新包缺少有效的 SHA-256 校验值，已拒绝下载")
	}
	if fileSHA256(destPath) == expected {
		if st, err := os.Stat(destPath); err == nil && onProgress != nil {
			onProgress(st.Size(), st.Size())
		}
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(destPath), 0o755); err != nil {
		return err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
	if err != nil {
		return err
	}
	client := &http.Client{
		Timeout: 3 * time.Minute,
		CheckRedirect: func(r *http.Request, via []*http.Request) error {
			if len(via) >= 5 {
				return fmt.Errorf("更新下载重定向次数过多")
			}
			return ValidateUpdateURL(r.URL.String())
		},
	}
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("下载更新包失败: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return fmt.Errorf("下载更新包失败，HTTP %d", resp.StatusCode)
	}

	tmpPath := destPath + ".part"
	f, err := os.OpenFile(tmpPath, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o755)
	if err != nil {
		return err
	}
	h := sha256.New()
	var src io.Reader = resp.Body
	if onProgress != nil {
		onProgress(0, resp.ContentLength)
		src = &progressReader{
			r:          resp.Body,
			total:      resp.ContentLength,
			lastPct:    -1,
			onProgress: onProgress,
		}
	}
	_, copyErr := io.Copy(io.MultiWriter(f, h), src)
	closeErr := f.Close()
	if copyErr != nil {
		_ = os.Remove(tmpPath)
		return copyErr
	}
	if closeErr != nil {
		_ = os.Remove(tmpPath)
		return closeErr
	}
	actual := hex.EncodeToString(h.Sum(nil))
	if actual != expected {
		_ = os.Remove(tmpPath)
		return fmt.Errorf("安装包 SHA-256 校验未通过，已终止更新")
	}
	_ = os.Remove(destPath)
	return os.Rename(tmpPath, destPath)
}

func extractPortableBinaries(zipPath, targetDir string) error {
	zr, err := zip.OpenReader(zipPath)
	if err != nil {
		return err
	}
	defer zr.Close()
	if err := os.MkdirAll(targetDir, 0o755); err != nil {
		return err
	}
	extractedMain := false
	for _, zf := range zr.File {
		base := filepath.Base(zf.Name)
		low := strings.ToLower(base)
		if low != "unimail.exe" && low != "unimail-mcp.exe" {
			continue
		}
		rc, err := zf.Open()
		if err != nil {
			return err
		}
		outPath := filepath.Join(targetDir, base)
		outFile, err := os.OpenFile(outPath, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o755)
		if err != nil {
			rc.Close()
			return err
		}
		_, copyErr := io.Copy(outFile, rc)
		rc.Close()
		outFile.Close()
		if copyErr != nil {
			return copyErr
		}
		if low == "unimail.exe" {
			extractedMain = true
		}
	}
	if !extractedMain {
		return fmt.Errorf("更新压缩包中未找到 UniMail.exe")
	}
	return nil
}

// StageUpdate downloads & verifies the update silently in background so restarting applies it in ~2 seconds.
func StageUpdate(ctx context.Context, rel UpdateRelease) (stagedPath string, isPortable bool, err error) {
	return StageUpdateWithProgress(ctx, rel, nil)
}

// StageUpdateWithProgress streams real-time download, verification, and extraction progress to the UI.
func StageUpdateWithProgress(ctx context.Context, rel UpdateRelease, onProgress func(UpdateProgress)) (stagedPath string, isPortable bool, err error) {
	emit := func(p UpdateProgress) {
		if onProgress != nil {
			p.Version = rel.Version
			onProgress(p)
		}
	}
	if err := ValidateUpdateVersion(rel.Version); err != nil {
		emit(UpdateProgress{Stage: "error", Message: err.Error()})
		return "", false, err
	}

	stageRoot := filepath.Join(os.TempDir(), "UniMail-Updates")
	usePortable := runtime.GOOS == "windows" && !isInstalledCopy() && strings.TrimSpace(rel.PortableURL) != ""

	makeDownloadCb := func(maxPct int) func(int64, int64) {
		return func(dl, total int64) {
			pct := 0
			if total > 0 {
				pct = int((dl * int64(maxPct)) / total)
				if pct > maxPct {
					pct = maxPct
				}
			}
			emit(UpdateProgress{
				Stage:           "downloading",
				Percent:         pct,
				BytesDownloaded: dl,
				TotalBytes:      total,
			})
		}
	}

	if usePortable {
		if err := ValidateUpdateURL(rel.PortableURL); err != nil {
			emit(UpdateProgress{Stage: "error", Message: err.Error()})
			return "", false, err
		}
		zipDest := filepath.Join(stageRoot, fmt.Sprintf("UniMail-%s-windows-x64.zip", rel.Version))
		if err := downloadFileWithSHA256(ctx, rel.PortableURL, zipDest, rel.PortableSHA256, makeDownloadCb(90)); err != nil {
			emit(UpdateProgress{Stage: "error", Message: err.Error()})
			return "", false, err
		}
		emit(UpdateProgress{Stage: "extracting", Percent: 95})
		binDir := filepath.Join(stageRoot, fmt.Sprintf("portable-%s", rel.Version))
		if err := extractPortableBinaries(zipDest, binDir); err != nil {
			emit(UpdateProgress{Stage: "error", Message: err.Error()})
			return "", false, err
		}
		emit(UpdateProgress{Stage: "ready", Percent: 100})
		return binDir, true, nil
	}

	if err := ValidateUpdateURL(rel.DownloadURL); err != nil {
		emit(UpdateProgress{Stage: "error", Message: err.Error()})
		return "", false, err
	}
	fileName := fmt.Sprintf("UniMail-%s-Setup.exe", rel.Version)
	if u, parseErr := url.Parse(rel.DownloadURL); parseErr == nil {
		cand := filepath.Base(u.Path)
		if reSafeUpdateFile.MatchString(cand) && strings.HasSuffix(strings.ToLower(cand), ".exe") {
			fileName = cand
		}
	}
	dest := filepath.Join(stageRoot, fileName)
	if err := downloadFileWithSHA256(ctx, rel.DownloadURL, dest, rel.SHA256, makeDownloadCb(94)); err != nil {
		emit(UpdateProgress{Stage: "error", Message: err.Error()})
		return "", false, err
	}
	emit(UpdateProgress{Stage: "verifying", Percent: 98})
	emit(UpdateProgress{Stage: "ready", Percent: 100})
	return dest, false, nil
}

// ApplyStagedUpdate launches a silent, zero-wizard in-place replacement that automatically restarts UniMail.
func ApplyStagedUpdate(stagedPath string, isPortable bool) error {
	if isPortable {
		exe, err := os.Executable()
		if err != nil {
			return err
		}
		targetDir := filepath.Dir(exe)
		if err := validateBatchPath(stagedPath); err != nil {
			return err
		}
		if err := validateBatchPath(targetDir); err != nil {
			return err
		}
		if err := validateBatchPath(exe); err != nil {
			return err
		}
		pid := os.Getpid()
		batPath := filepath.Join(os.TempDir(), fmt.Sprintf("unimail-portable-update-%d.cmd", pid))
		script := fmt.Sprintf("@echo off\r\n"+
			"setlocal\r\n"+
			"set \"PID=%d\"\r\n"+
			"set \"SRC=%s\"\r\n"+
			"set \"DST=%s\"\r\n"+
			"set \"EXE=%s\"\r\n"+
			":waitloop\r\n"+
			"tasklist /FI \"PID eq %%PID%%\" 2>NUL | find /I \"%%PID%%\" >NUL\r\n"+
			"if not errorlevel 1 (\r\n"+
			"  ping -n 1 -w 300 127.0.0.1 >NUL\r\n"+
			"  goto waitloop\r\n"+
			")\r\n"+
			"copy /Y \"%%SRC%%\\UniMail.exe\" \"%%DST%%\\UniMail.exe\" >NUL\r\n"+
			"if exist \"%%SRC%%\\unimail-mcp.exe\" copy /Y \"%%SRC%%\\unimail-mcp.exe\" \"%%DST%%\\unimail-mcp.exe\" >NUL\r\n"+
			"start \"\" \"%%EXE%%\"\r\n"+
			"rmdir /S /Q \"%%SRC%%\" >NUL 2>&1\r\n"+
			"del \"%%~f0\" >NUL 2>&1\r\n",
			pid, stagedPath, targetDir, exe,
		)
		if err := os.WriteFile(batPath, []byte(script), 0o755); err != nil {
			return err
		}
		cmd := exec.Command("cmd", "/C", batPath)
		hideConsoleWindow(cmd)
		return cmd.Start()
	}

	if strings.HasSuffix(strings.ToLower(stagedPath), ".exe") {
		// Launch NSIS silently (/S) — zero wizard, zero UAC, .onInstSuccess relaunches UniMail.exe automatically!
		cmd := exec.Command(stagedPath, "/S")
		hideConsoleWindow(cmd)
		if err := cmd.Start(); err != nil {
			return fmt.Errorf("启动静默更新程序失败: %w", err)
		}
	}
	return nil
}

// DownloadAndLaunchInstaller downloads a verified installer from a trusted HTTPS URL and launches silent /S self-update.
func DownloadAndLaunchInstaller(ctx context.Context, downloadURL, expectedSHA256 string) (string, error) {
	if err := ValidateUpdateURL(downloadURL); err != nil {
		return "", err
	}
	stageRoot := filepath.Join(os.TempDir(), "UniMail-Updates")
	fileName := "UniMail-Setup.exe"
	if u, err := url.Parse(downloadURL); err == nil {
		cand := filepath.Base(u.Path)
		if reSafeUpdateFile.MatchString(cand) && strings.HasSuffix(strings.ToLower(cand), ".exe") {
			fileName = cand
		}
	}
	dest := filepath.Join(stageRoot, fileName)
	if err := downloadFileWithSHA256(ctx, downloadURL, dest, expectedSHA256, nil); err != nil {
		return "", err
	}
	if err := ApplyStagedUpdate(dest, false); err != nil {
		return dest, err
	}
	return dest, nil
}
