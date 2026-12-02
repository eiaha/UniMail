package services

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"unimail-windows/internal/models"
)

const AppcastURL = "https://unimail.51clb.com/appcast.json"

type UpdateRelease struct {
	Version     string `json:"version"`
	Build       int    `json:"build"`
	PubDate     string `json:"pubDate"`
	MinOS       string `json:"minOS"`
	DownloadURL string `json:"downloadUrl"`
	PortableURL string `json:"portableUrl,omitempty"`
	SHA256      string `json:"sha256,omitempty"`
	Notes       string `json:"notes,omitempty"`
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

// DownloadAndLaunchInstaller downloads the Windows Setup.exe, verifies SHA-256, and starts it.
func DownloadAndLaunchInstaller(ctx context.Context, downloadURL, expectedSHA256 string) (string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, downloadURL, nil)
	if err != nil {
		return "", err
	}
	client := &http.Client{Timeout: 3 * time.Minute}
	resp, err := client.Do(req)
	if err != nil {
		return "", fmt.Errorf("下载更新包失败: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", fmt.Errorf("下载更新包失败，HTTP %d", resp.StatusCode)
	}

	fileName := filepath.Base(downloadURL)
	if fileName == "" || fileName == "." || fileName == "/" {
		fileName = "UniMail-Update-Setup.exe"
	}
	dest := filepath.Join(os.TempDir(), fileName)
	f, err := os.OpenFile(dest, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o755)
	if err != nil {
		return "", err
	}
	h := sha256.New()
	_, copyErr := io.Copy(io.MultiWriter(f, h), resp.Body)
	closeErr := f.Close()
	if copyErr != nil {
		_ = os.Remove(dest)
		return "", copyErr
	}
	if closeErr != nil {
		_ = os.Remove(dest)
		return "", closeErr
	}

	expected := strings.ToLower(strings.TrimSpace(expectedSHA256))
	actual := hex.EncodeToString(h.Sum(nil))
	if expected != "" && actual != expected {
		_ = os.Remove(dest)
		return "", fmt.Errorf("安装包 SHA-256 校验未通过，已终止安装")
	}

	if strings.HasSuffix(strings.ToLower(dest), ".exe") {
		if err := exec.Command(dest).Start(); err != nil {
			return dest, fmt.Errorf("启动安装向导失败: %w", err)
		}
	}
	return dest, nil
}
