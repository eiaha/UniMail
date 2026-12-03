import React, { useState } from 'react';
import { X, ShieldCheck, Globe, CheckCircle2, Loader2 } from 'lucide-react';
import {
  AccountColor, AuthMethod, MailAccount, OAuthTokenBundle, ProviderPreset, SecurityMode,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';

interface AddAccountModalProps {
  providers: ProviderPreset[];
  onClose: () => void;
  onSaved: (acc: MailAccount) => void;
}

export const AddAccountModal: React.FC<AddAccountModalProps> = ({ providers, onClose, onSaved }) => {
  const { t, tr, lang } = useI18n();
  const [selectedPreset, setSelectedPreset] = useState<ProviderPreset>(providers[0]);
  const [email, setEmail] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [authMethod, setAuthMethod] = useState<AuthMethod>('password');
  const [password, setPassword] = useState('');
  const [oauthBundle, setOauthBundle] = useState<OAuthTokenBundle | null>(null);
  const [imapHost, setImapHost] = useState(providers[0]?.imapHost ?? 'imap.qq.com');
  const [imapPort, setImapPort] = useState(providers[0]?.imapPort ?? 993);
  const [imapSecurity, setImapSecurity] = useState<SecurityMode>(providers[0]?.imapSecurity ?? 'implicitTLS');
  const [smtpHost, setSmtpHost] = useState(providers[0]?.smtpHost ?? 'smtp.qq.com');
  const [smtpPort, setSmtpPort] = useState(providers[0]?.smtpPort ?? 465);
  const [smtpSecurity, setSmtpSecurity] = useState<SecurityMode>(providers[0]?.smtpSecurity ?? 'implicitTLS');
  const [requiresIMAPID, setRequiresIMAPID] = useState(providers[0]?.requiresIMAPID ?? false);
  const [color, setColor] = useState<AccountColor>(providers[0]?.defaultColor ?? 'blue');
  const [showAdvanced, setShowAdvanced] = useState(false);
  const [busy, setBusy] = useState(false);
  const [statusMsg, setStatusMsg] = useState('');
  const [errMsg, setErrMsg] = useState('');

  const pickPreset = (p: ProviderPreset) => {
    setSelectedPreset(p);
    setImapHost(p.imapHost);
    setImapPort(p.imapPort);
    setImapSecurity(p.imapSecurity);
    setSmtpHost(p.smtpHost);
    setSmtpPort(p.smtpPort);
    setSmtpSecurity(p.smtpSecurity);
    setRequiresIMAPID(p.requiresIMAPID);
    setColor(p.defaultColor);
    setAuthMethod(p.supportsOAuth ? 'oauth2' : 'password');
    setOauthBundle(null);
    setErrMsg('');
  };

  const handleEmailChange = async (val: string) => {
    setEmail(val);
    if (val.includes('@') && val.split('@')[1]?.includes('.')) {
      try {
        const det = await api.detectProvider(val);
        setSelectedPreset(det.preset);
        setImapHost(det.imapHost || det.preset.imapHost);
        setImapPort(det.preset.imapPort);
        setImapSecurity(det.preset.imapSecurity);
        setSmtpHost(det.smtpHost || det.preset.smtpHost);
        setSmtpPort(det.preset.smtpPort);
        setSmtpSecurity(det.preset.smtpSecurity);
        setRequiresIMAPID(det.preset.requiresIMAPID);
        setColor(det.preset.defaultColor);
        if (det.preset.supportsOAuth) setAuthMethod('oauth2');
      } catch {
        // ignore detection error
      }
    }
  };

  const handleOAuthLogin = async () => {
    setBusy(true);
    setErrMsg('');
    setStatusMsg(t('正在打开浏览器进行 OAuth 2.0 安全授权…'));
    try {
      const bundle = await api.startOAuthLogin(selectedPreset.id, '', '');
      setOauthBundle(bundle);
      if (bundle.email && !email) setEmail(bundle.email);
      const who = bundle.email || email || selectedPreset.name;
      setStatusMsg(tr(`授权成功：${who}`, `Authorized: ${who}`, `認証成功：${who}`));
    } catch (e) {
      setErrMsg(String(e));
      setStatusMsg('');
    } finally {
      setBusy(false);
    }
  };

  const buildAccount = (): MailAccount => ({
    id: '',
    displayName: displayName.trim() || selectedPreset.name,
    emailAddress: email.trim(),
    providerId: selectedPreset.id,
    imapHost: imapHost.trim(),
    imapPort,
    imapSecurity,
    smtpHost: smtpHost.trim(),
    smtpPort,
    smtpSecurity,
    authMethod,
    oauthProvider: authMethod === 'oauth2' ? selectedPreset.id : '',
    requiresIMAPID,
    signature: '',
    color,
    isEnabled: true,
    isDemo: false,
  });

  const handleTest = async () => {
    setBusy(true);
    setErrMsg('');
    setStatusMsg(t('正在测试 IMAP 加密连接…'));
    try {
      await api.testAccountConnection(buildAccount(), password, oauthBundle?.accessToken ?? '');
      setStatusMsg(t('连接测试通过 ✓'));
    } catch (e) {
      setErrMsg(String(e));
      setStatusMsg('');
    } finally {
      setBusy(false);
    }
  };

  const handleSave = async () => {
    if (!email.trim().includes('@')) {
      setErrMsg(t('请输入有效的邮箱地址'));
      return;
    }
    if (authMethod === 'password' && !password.trim()) {
      setErrMsg(t('请输入客户端授权码或密码'));
      return;
    }
    if (authMethod === 'oauth2' && !oauthBundle) {
      setErrMsg(t('请先点击按钮完成浏览器 OAuth 2.0 授权'));
      return;
    }
    setBusy(true);
    setErrMsg('');
    try {
      const saved = await api.saveAccount(buildAccount(), password, oauthBundle ?? undefined);
      onSaved(saved);
      onClose();
    } catch (e) {
      setErrMsg(String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-window" style={{ width: 'min(760px, 94vw)' }} onClick={(e) => e.stopPropagation()}>
        <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
          <strong>{t('添加邮箱账号')}</strong>
          <button type="button" className="btn-icon" onClick={onClose}><X size={16} /></button>
        </div>

        <div style={{ padding: 20, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 16 }}>
          {/* Provider Quick Presets */}
          <div>
            <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--ink-3)', marginBottom: 8 }}>
              {t('选择邮箱服务商（或直接输入邮箱自动识别）')}
            </div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(112px, 1fr))', gap: 7 }}>
              {providers.map((p) => {
                const active = selectedPreset.id === p.id;
                const hex = ACCOUNT_COLOR_HEX[p.defaultColor] ?? '#0071e3';
                return (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => pickPreset(p)}
                    style={{
                      padding: '8px 10px',
                      borderRadius: 10,
                      border: `1.5px solid ${active ? hex : 'var(--hairline)'}`,
                      background: active ? `${hex}14` : 'var(--bg-paper)',
                      textAlign: 'left',
                      fontSize: 12,
                      fontWeight: active ? 700 : 500,
                    }}
                  >
                    <div style={{ color: hex, fontSize: 10.5, fontWeight: 700 }}>{p.shortBadge}</div>
                    <div style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{p.name}</div>
                  </button>
                );
              })}
            </div>
          </div>

          {/* Auth Mode Toggle for Gmail / Outlook */}
          {selectedPreset.supportsOAuth && (
            <div style={{ display: 'flex', gap: 8 }}>
              <button
                type="button"
                className={`btn ${authMethod === 'oauth2' ? 'btn-primary' : ''}`}
                onClick={() => setAuthMethod('oauth2')}
              >
                <Globe size={14} /> {t('OAuth 2.0 浏览器授权（推荐）')}
              </button>
              <button
                type="button"
                className={`btn ${authMethod === 'password' ? 'btn-primary' : ''}`}
                onClick={() => setAuthMethod('password')}
              >
                {t('应用专用密码 / IMAP')}
              </button>
            </div>
          )}

          {/* Main Credentials Form */}
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <div>
              <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>{t('邮箱地址')}</label>
              <input
                className="input-field"
                placeholder="name@example.com"
                value={email}
                onChange={(e) => void handleEmailChange(e.target.value)}
              />
            </div>
            <div>
              <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>{t('账号显示名称')}</label>
              <input
                className="input-field"
                placeholder={selectedPreset.name}
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
              />
            </div>
          </div>

          {authMethod === 'oauth2' ? (
            <div className="card" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
              <div>
                <div style={{ fontWeight: 600, fontSize: 13.5 }}>
                  {oauthBundle
                    ? t('已完成 OAuth 2.0 安全授权')
                    : tr(
                        `通过浏览器授权登录 ${selectedPreset.name}`,
                        `Sign in to ${selectedPreset.name} via Browser`,
                        `ブラウザで ${selectedPreset.name} にログイン`,
                      )}
                </div>
                <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 2 }}>
                  {t('采用 RFC 7636 PKCE 协议，令牌使用本机 AES-256-GCM 加密存储并自动刷新。')}
                </div>
              </div>
              <button type="button" className="btn btn-primary" disabled={busy} onClick={() => void handleOAuthLogin()}>
                {busy ? <Loader2 size={14} className="spin" /> : oauthBundle ? <CheckCircle2 size={14} /> : <Globe size={14} />}
                <span>{oauthBundle ? t('重新授权') : t('打开浏览器授权')}</span>
              </button>
            </div>
          ) : (
            <div>
              <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>
                {selectedPreset.requiresAppPassword ? t('客户端授权码 / 应用专用密码') : t('邮箱密码')}
              </label>
              <input
                type="password"
                className="input-field"
                placeholder={t('粘贴 16 位授权码或客户端专用密码')}
                value={password}
                onChange={(e) => setPassword(e.target.value)}
              />
            </div>
          )}

          {/* Provider Step-by-Step Auth Guide */}
          <div className="card" style={{ background: 'var(--bg-list)' }}>
            <div style={{ fontSize: 12.5, fontWeight: 700, marginBottom: 6, display: 'flex', alignItems: 'center', gap: 6 }}>
              <ShieldCheck size={14} style={{ color: 'var(--accent)' }} />
              <span>
                {lang === 'zh-Hans'
                  ? selectedPreset.authGuideTitle
                  : tr(
                      selectedPreset.authGuideTitle,
                      `${selectedPreset.name} — Setup Guide`,
                      `${selectedPreset.name} — 接続ガイド`,
                    )}
              </span>
            </div>
            {lang === 'zh-Hans' ? (
              <>
                <ol style={{ paddingLeft: 18, fontSize: 12, color: 'var(--ink-2)', lineHeight: 1.7 }}>
                  {selectedPreset.authGuideSteps.map((s, i) => (
                    <li key={i}>{s}</li>
                  ))}
                </ol>
                {selectedPreset.notes && (
                  <div style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 6 }}>提示：{selectedPreset.notes}</div>
                )}
              </>
            ) : (
              <ol style={{ paddingLeft: 18, fontSize: 12, color: 'var(--ink-2)', lineHeight: 1.7 }}>
                <li>
                  {tr(
                    '',
                    `Enable IMAP/SMTP access in your ${selectedPreset.name} web settings.`,
                    `${selectedPreset.name} のウェブ設定で IMAP/SMTP アクセスを有効にしてください。`,
                  )}
                </li>
                <li>
                  {selectedPreset.supportsOAuth
                    ? tr(
                        '',
                        'Use Browser OAuth 2.0 above (recommended), or generate an App Password in your account security page.',
                        '上のブラウザ OAuth 2.0 認証（推奨）を使うか、セキュリティ設定でアプリパスワードを生成してください。',
                      )
                    : tr(
                        '',
                        'Generate an App-Specific Password / Authorization Code in security settings and paste it above.',
                        'セキュリティ設定でアプリ専用パスワード / 認証コードを発行し、上に貼り付けてください。',
                      )}
                </li>
                <li>
                  {tr(
                    '',
                    `Server auto-configured: IMAP ${imapHost}:${imapPort}, SMTP ${smtpHost}:${smtpPort}.`,
                    `サーバー自動設定済み：IMAP ${imapHost}:${imapPort}、SMTP ${smtpHost}:${smtpPort}。`,
                  )}
                </li>
              </ol>
            )}
          </div>

          {/* Account Color + Advanced Server Settings */}
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <span style={{ fontSize: 12, color: 'var(--ink-2)' }}>{t('账号色标：')}</span>
              {(Object.keys(ACCOUNT_COLOR_HEX) as AccountColor[]).map((c) => (
                <button
                  key={c}
                  type="button"
                  onClick={() => setColor(c)}
                  style={{
                    width: 18,
                    height: 18,
                    borderRadius: '50%',
                    border: color === c ? '2.5px solid var(--ink)' : '1px solid transparent',
                    background: ACCOUNT_COLOR_HEX[c],
                  }}
                />
              ))}
            </div>
            <button
              type="button"
              style={{ border: 'none', background: 'transparent', fontSize: 12, color: 'var(--accent)' }}
              onClick={() => setShowAdvanced((v) => !v)}
            >
              {showAdvanced ? t('收起服务器配置') : t('展开 IMAP / SMTP 服务器配置')}
            </button>
          </div>

          {showAdvanced && (
            <div className="card" style={{ display: 'grid', gridTemplateColumns: '1fr 90px 1fr 90px', gap: 10 }}>
              <div>
                <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('IMAP 服务器')}</label>
                <input className="input-field" value={imapHost} onChange={(e) => setImapHost(e.target.value)} />
              </div>
              <div>
                <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('端口')}</label>
                <input type="number" className="input-field" value={imapPort} onChange={(e) => setImapPort(Number(e.target.value))} />
              </div>
              <div>
                <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('SMTP 服务器')}</label>
                <input className="input-field" value={smtpHost} onChange={(e) => setSmtpHost(e.target.value)} />
              </div>
              <div>
                <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('端口')}</label>
                <input type="number" className="input-field" value={smtpPort} onChange={(e) => setSmtpPort(Number(e.target.value))} />
              </div>
              <label style={{ gridColumn: 'span 4', fontSize: 12, display: 'flex', alignItems: 'center', gap: 6 }}>
                <input type="checkbox" checked={requiresIMAPID} onChange={(e) => setRequiresIMAPID(e.target.checked)} />
                <span>{t('发送 RFC 2971 IMAP ID 客户端声明（网易 163/126 必备）')}</span>
              </label>
            </div>
          )}

          {statusMsg && <div style={{ fontSize: 12.5, color: '#16a34a', fontWeight: 500 }}>{statusMsg}</div>}
          {errMsg && <div style={{ fontSize: 12.5, color: '#e5484d' }}>{errMsg}</div>}

          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
            <button type="button" className="btn" disabled={busy} onClick={() => void handleTest()}>{t('测试连接')}</button>
            <button type="button" className="btn btn-primary" disabled={busy} onClick={() => void handleSave()}>
              {t('保存并开始同步')}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
