package protocols

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"html"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"

	"unimail-mobilecore/internal/models"
)

type OAuthSpec struct {
	ID            string
	AuthEndpoint  string
	TokenEndpoint string
	Scopes        []string
	RedirectHost  string
	ClientID      string
	ClientSecret  string
	ExtraParams   map[string]string
}

func OAuthSpecForProvider(providerID string) OAuthSpec {
	switch strings.ToLower(providerID) {
	case "outlook", "microsoft", "hotmail", "live":
		return OAuthSpec{
			ID:            "microsoft",
			AuthEndpoint:  "https://login.microsoftonline.com/common/oauth2/v2.0/authorize",
			TokenEndpoint: "https://login.microsoftonline.com/common/oauth2/v2.0/token",
			Scopes: []string{
				"offline_access",
				"openid",
				"email",
				"https://outlook.office.com/IMAP.AccessAsUser.All",
				"https://outlook.office.com/SMTP.Send",
			},
			RedirectHost: "localhost",
			ClientID:     strings.TrimSpace(os.Getenv("UNIMAIL_MICROSOFT_CLIENT_ID")),
			ExtraParams:  map[string]string{"prompt": "select_account"},
		}
	default:
		return OAuthSpec{
			ID:            "google",
			AuthEndpoint:  "https://accounts.google.com/o/oauth2/v2/auth",
			TokenEndpoint: "https://oauth2.googleapis.com/token",
			Scopes:        []string{"openid", "email", "profile", "https://mail.google.com/"},
			RedirectHost:  "127.0.0.1",
			ClientID:      strings.TrimSpace(os.Getenv("UNIMAIL_GOOGLE_CLIENT_ID")),
			ClientSecret:  strings.TrimSpace(os.Getenv("UNIMAIL_GOOGLE_CLIENT_SECRET")),
			ExtraParams:   map[string]string{"access_type": "offline", "prompt": "consent"},
		}
	}
}

// AuthorizeWithBrowser launches an RFC 7636 PKCE OAuth 2.0 loopback flow in the user's default browser.
func AuthorizeWithBrowser(ctx context.Context, providerID, customClientID, customClientSecret string) (*models.OAuthTokenBundle, error) {
	return StartOAuthLogin(ctx, providerID, customClientID, customClientSecret, nil)
}

// StartOAuthLogin launches an RFC 7636 PKCE OAuth 2.0 loopback flow and invokes openURL
// (e.g. Android Chrome Custom Tabs via gomobile OAuthOpener) when provided, falling back to OpenSystemURL.
func StartOAuthLogin(ctx context.Context, providerID, customClientID, customClientSecret string, openURL func(string) error) (*models.OAuthTokenBundle, error) {
	spec := OAuthSpecForProvider(providerID)
	if strings.TrimSpace(customClientID) != "" {
		spec.ClientID = strings.TrimSpace(customClientID)
		spec.ClientSecret = strings.TrimSpace(customClientSecret)
	}

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return nil, fmt.Errorf("无法启动本地 OAuth 回调监听端口: %w", err)
	}
	port := ln.Addr().(*net.TCPAddr).Port
	redirectURI := fmt.Sprintf("http://%s:%d/callback", spec.RedirectHost, port)

	verifierBytes := make([]byte, 32)
	_, _ = rand.Read(verifierBytes)
	codeVerifier := base64.RawURLEncoding.EncodeToString(verifierBytes)
	sum := sha256.Sum256([]byte(codeVerifier))
	codeChallenge := base64.RawURLEncoding.EncodeToString(sum[:])

	stateBytes := make([]byte, 16)
	_, _ = rand.Read(stateBytes)
	state := base64.RawURLEncoding.EncodeToString(stateBytes)

	type cbResult struct {
		code string
		err  error
	}
	resCh := make(chan cbResult, 1)
	var sendOnce sync.Once
	sendResult := func(r cbResult) {
		sendOnce.Do(func() {
			resCh <- r
		})
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/callback", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		if q.Get("state") != state {
			http.Error(w, "Invalid OAuth state", http.StatusBadRequest)
			return
		}
		if errMsg := q.Get("error"); errMsg != "" {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			_, _ = w.Write([]byte("<html><body style='font-family:sans-serif;text-align:center;padding:48px;'><h2>授权已取消或失败</h2><p>" + html.EscapeString(errMsg) + "</p><p>您可以关闭此标签页并返回 UniMail。</p></body></html>"))
			sendResult(cbResult{err: fmt.Errorf("OAuth 授权失败: %s", errMsg)})
			return
		}
		code := q.Get("code")
		if code == "" {
			http.Error(w, "Missing OAuth authorization code", http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write([]byte("<html><body style='font-family:system-ui,-apple-system,Roboto,sans-serif;text-align:center;padding:56px;'><h2>UniMail 授权成功 ✓</h2><p>您现在可以关闭此浏览器标签页并返回 UniMail。</p></body></html>"))
		sendResult(cbResult{code: code})
	})

	srv := &http.Server{Handler: mux}
	go func() { _ = srv.Serve(ln) }()
	defer func() {
		shutCtx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = srv.Shutdown(shutCtx)
	}()

	q := url.Values{}
	q.Set("client_id", spec.ClientID)
	q.Set("response_type", "code")
	q.Set("redirect_uri", redirectURI)
	q.Set("scope", strings.Join(spec.Scopes, " "))
	q.Set("state", state)
	q.Set("code_challenge", codeChallenge)
	q.Set("code_challenge_method", "S256")
	for k, v := range spec.ExtraParams {
		q.Set(k, v)
	}
	authURL := spec.AuthEndpoint + "?" + q.Encode()
	opener := openURL
	if opener == nil {
		opener = OpenSystemURL
	}
	if err := opener(authURL); err != nil {
		return nil, fmt.Errorf("无法打开系统浏览器: %w", err)
	}

	waitCtx, cancel := context.WithTimeout(ctx, 3*time.Minute)
	defer cancel()

	var code string
	select {
	case r := <-resCh:
		if r.err != nil {
			return nil, r.err
		}
		code = r.code
	case <-waitCtx.Done():
		return nil, fmt.Errorf("OAuth 浏览器授权超时")
	}

	form := url.Values{}
	form.Set("client_id", spec.ClientID)
	form.Set("grant_type", "authorization_code")
	form.Set("code", code)
	form.Set("redirect_uri", redirectURI)
	form.Set("code_verifier", codeVerifier)
	if spec.ClientSecret != "" {
		form.Set("client_secret", spec.ClientSecret)
	}
	return exchangeOAuthToken(ctx, spec, form)
}

func RefreshOAuthToken(ctx context.Context, bundle models.OAuthTokenBundle) (*models.OAuthTokenBundle, error) {
	spec := OAuthSpecForProvider(bundle.ProviderID)
	clientID := bundle.ClientID
	if clientID == "" {
		clientID = spec.ClientID
	}
	clientSecret := bundle.ClientSecret
	if clientSecret == "" {
		clientSecret = spec.ClientSecret
	}
	form := url.Values{}
	form.Set("client_id", clientID)
	form.Set("grant_type", "refresh_token")
	form.Set("refresh_token", bundle.RefreshToken)
	if spec.ID == "microsoft" && len(spec.Scopes) > 0 {
		// Microsoft Entra ID requires resource-qualified Outlook scopes on refresh so the minted token
		// always retains the https://outlook.office.com/IMAP.AccessAsUser.All audience.
		form.Set("scope", strings.Join(spec.Scopes, " "))
	}
	if clientSecret != "" {
		form.Set("client_secret", clientSecret)
	}
	refreshed, err := exchangeOAuthToken(ctx, spec, form)
	if err != nil {
		return nil, err
	}
	if refreshed.RefreshToken == "" {
		refreshed.RefreshToken = bundle.RefreshToken
	}
	if refreshed.Email == "" {
		refreshed.Email = bundle.Email
	}
	if spec.ID == "microsoft" && len(spec.Scopes) > 0 {
		refreshed.Scope = strings.Join(spec.Scopes, " ")
	}
	refreshed.ClientID = clientID
	refreshed.ClientSecret = clientSecret
	refreshed.ProviderID = spec.ID
	return refreshed, nil
}

func exchangeOAuthToken(ctx context.Context, spec OAuthSpec, form url.Values) (*models.OAuthTokenBundle, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, spec.TokenEndpoint, strings.NewReader(form.Encode()))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("请求 OAuth Token 失败: %w", err)
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	if resp.StatusCode >= 400 {
		return nil, fmt.Errorf("OAuth Token 端点返回 %d: %s", resp.StatusCode, string(body))
	}
	var payload struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
		ExpiresIn    int    `json:"expires_in"`
		Scope        string `json:"scope"`
		TokenType    string `json:"token_type"`
		IDToken      string `json:"id_token"`
	}
	if err := json.Unmarshal(body, &payload); err != nil {
		return nil, err
	}
	exp := time.Now().Add(time.Duration(max(payload.ExpiresIn, 300)) * time.Second)
	email := extractEmailFromJWT(payload.IDToken)
	return &models.OAuthTokenBundle{
		AccessToken:  payload.AccessToken,
		RefreshToken: payload.RefreshToken,
		ExpiresAt:    exp,
		Scope:        payload.Scope,
		TokenType:    payload.TokenType,
		ClientID:     spec.ClientID,
		ClientSecret: spec.ClientSecret,
		ProviderID:   spec.ID,
		Email:        email,
	}, nil
}

func extractEmailFromJWT(jwt string) string {
	parts := strings.Split(jwt, ".")
	if len(parts) < 2 {
		return ""
	}
	raw, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return ""
	}
	var claims struct {
		Email             string `json:"email"`
		PreferredUsername string `json:"preferred_username"`
	}
	if json.Unmarshal(raw, &claims) != nil {
		return ""
	}
	if claims.Email != "" {
		return claims.Email
	}
	return claims.PreferredUsername
}
