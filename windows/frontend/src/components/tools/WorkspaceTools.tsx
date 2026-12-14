import React, { useEffect, useState } from 'react';
import {
  Paperclip, Download, Filter, Plus, Play, Trash2, Users, Star, PenSquare,
  FileCode2, Palette, Check, HardDrive, FolderOpen, Cloud, Cpu, Copy, HelpCircle, Lock, Globe,
} from 'lucide-react';
import {
  AppLanguagePref, AppPreferences, AttachmentCatalogItem, ContactSummary, MailAccount, MailRule,
  MailTemplate, MCPInfo, StorageStatus, UpdateCheckResult, UpdateProgress, VisualVibeId,
} from '../../types/mail';
import { CURATED_THEMES, getThemeText } from '../../themes/themes';
import { api } from '../../services/bridge';
import { LANGUAGE_LABELS, resolveSystemLang, useI18n } from '../../i18n';

interface ToolRouterProps {
  tool: 'attachments' | 'rules' | 'contacts' | 'templates' | 'themes' | 'storage' | 'mcp' | 'help';
  appVersion: string;
  accounts: MailAccount[];
  prefs: AppPreferences;
  mcpInfo: MCPInfo;
  updateResult?: UpdateCheckResult | null;
  updateProgress?: UpdateProgress | null;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
  onSwitchLanguage: (lang: AppLanguagePref) => void;
  onComposeWith: (opts: { to?: string; subject?: string; body?: string }) => void;
  onToast: (msg: string) => void;
  onUpdateNotice: (dlg: { title: string; body: string; isError?: boolean }) => void;
  onRefreshMail: () => void;
}

export const WorkspaceTools: React.FC<ToolRouterProps> = ({
  tool,
  appVersion,
  accounts,
  prefs,
  mcpInfo,
  updateResult,
  updateProgress,
  onUpdatePrefs,
  onSwitchLanguage,
  onComposeWith,
  onToast,
  onUpdateNotice,
  onRefreshMail,
}) => {
  switch (tool) {
    case 'attachments':
      return <AttachmentsTool onToast={onToast} />;
    case 'rules':
      return <RulesTool accounts={accounts} onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'contacts':
      return <ContactsTool onComposeWith={onComposeWith} onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'templates':
      return <TemplatesTool onComposeWith={onComposeWith} onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'themes':
      return (
        <ThemeGalleryTool
          prefs={prefs}
          onUpdatePrefs={onUpdatePrefs}
          onSwitchLanguage={onSwitchLanguage}
          onToast={onToast}
          onRefreshMail={onRefreshMail}
        />
      );
    case 'storage':
      return <StorageBackupTool onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'mcp':
      return <MCPSetupTool mcpInfo={mcpInfo} onToast={onToast} />;
    case 'help':
      return (
        <HelpCenterTool
          appVersion={appVersion}
          updateResult={updateResult}
          updateProgress={updateProgress}
          onToast={onToast}
          onUpdateNotice={onUpdateNotice}
        />
      );
  }
};

// 1. Attachment Center
const AttachmentsTool: React.FC<{ onToast: (m: string) => void }> = ({ onToast }) => {
  const { t, tr } = useI18n();
  const [items, setItems] = useState<AttachmentCatalogItem[]>([]);
  const [cat, setCat] = useState('全部');
  const [q, setQ] = useState('');

  useEffect(() => {
    void api.getAttachmentCatalog().then(setItems).catch(() => setItems([]));
  }, []);

  const categories = [
    { key: '全部', label: t('全部') },
    { key: '文档', label: t('文档') },
    { key: '图片', label: t('图片') },
    { key: '压缩包', label: t('压缩包') },
    { key: '其他', label: t('其他') },
  ];

  const categoryLabel = (raw: string) => categories.find((c) => c.key === raw)?.label ?? raw;

  const filtered = items.filter((it) => {
    if (cat !== '全部' && it.category !== cat) return false;
    if (q.trim() && !`${it.filename} ${it.messageSubject} ${it.senderName}`.toLowerCase().includes(q.toLowerCase())) {
      return false;
    }
    return true;
  });

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('附件中心')}</h2>
          <p>{t('跨账号统一检索全部历史文档、图片与压缩包，一键保存到本机。')}</p>
        </div>
        <input className="input-field" style={{ width: 220 }} placeholder={t('搜索文件名或发件人...')} value={q} onChange={(e) => setQ(e.target.value)} />
      </div>
      <div className="tool-content">
        <div style={{ display: 'flex', gap: 6, marginBottom: 14 }}>
          {categories.map((c) => (
            <button key={c.key} type="button" className={`filter-chip ${cat === c.key ? 'active' : ''}`} onClick={() => setCat(c.key)}>
              {c.label}
            </button>
          ))}
        </div>
        {filtered.length === 0 ? (
          <div className="card" style={{ textAlign: 'center', padding: 40, color: 'var(--ink-3)' }}>{t('暂无匹配的邮件附件')}</div>
        ) : (
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(290px, 1fr))', gap: 12 }}>
            {filtered.map((att) => (
              <div key={att.id} className="card" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontWeight: 600, fontSize: 13.5, display: 'flex', alignItems: 'center', gap: 6 }}>
                    <Paperclip size={13} style={{ color: 'var(--accent)', flexShrink: 0 }} />
                    <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{att.filename}</span>
                  </div>
                  <div style={{ fontSize: 11.5, color: 'var(--ink-2)', marginTop: 4, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {att.messageSubject}
                  </div>
                  <div style={{ fontSize: 11, color: 'var(--ink-3)', marginTop: 2 }}>
                    {att.senderName || att.senderAddress} · {(att.size / 1024).toFixed(1)} KB · {categoryLabel(att.category)}
                  </div>
                </div>
                <button
                  type="button"
                  className="btn"
                  onClick={async () => {
                    const dest = await api.saveAttachmentToDisk(att.id);
                    if (dest) onToast(tr(`已保存到 ${dest}`, `Saved to ${dest}`, `${dest} に保存しました`));
                  }}
                >
                  <Download size={13} /> {t('保存')}
                </button>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

// 2. Auto-Rules
const RulesTool: React.FC<{ accounts: MailAccount[]; onToast: (m: string) => void; onRefreshMail: () => void }> = ({
  accounts, onToast, onRefreshMail,
}) => {
  const { t, tr } = useI18n();
  const [rules, setRules] = useState<MailRule[]>([]);
  const [name, setName] = useState('');
  const [keyword, setKeyword] = useState('');
  const [field, setField] = useState<MailRule['matchField']>('any');
  const [action, setAction] = useState<MailRule['action']>('mark_read');

  const reload = () => void api.getRules().then(setRules).catch(() => setRules([]));
  useEffect(reload, []);

  const fieldLabel = (f: MailRule['matchField']) =>
    ({ any: t('任意字段'), from: t('发件人'), subject: t('主题'), body: t('正文/摘要') })[f] ?? f;

  const actionLabel = (a: MailRule['action']) =>
    ({ mark_read: t('标为已读'), star: t('添加星标'), archive: t('自动归档'), delete: t('移入废纸篓'), move_to_folder: tr('移动文件夹', 'Move to folder', 'フォルダへ移動') })[a] ?? a;

  const addRule = async () => {
    if (!name.trim() || !keyword.trim()) return;
    await api.saveRule({
      id: '',
      name: name.trim(),
      isEnabled: true,
      matchField: field,
      matchKeyword: keyword.trim(),
      action,
    });
    setName('');
    setKeyword('');
    reload();
    onToast(t('已新增自动规则'));
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('自动规则')}</h2>
          <p>{t('收信时自动匹配关键词（逗号分隔多个条件），执行标已读、加星标、归档或删除。')}</p>
        </div>
        <button
          type="button"
          className="btn btn-primary"
          onClick={async () => {
            const n = await api.runRulesNow();
            onRefreshMail();
            onToast(tr(`规则执行完成，共处理 ${n} 封邮件`, `Rules completed: ${n} email${n === 1 ? '' : 's'} processed`, `ルールを実行しました（${n} 件処理）`));
          }}
        >
          <Play size={13} /> {t('立即执行全部规则')}
        </button>
      </div>

      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="card" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 140px 140px auto', gap: 10, alignItems: 'end' }}>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('规则名称')}</label>
            <input className="input-field" placeholder={t('例如：发票自动标星')} value={name} onChange={(e) => setName(e.target.value)} />
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('关键词（逗号分隔）')}</label>
            <input className="input-field" placeholder={t('发票, 报销, invoice')} value={keyword} onChange={(e) => setKeyword(e.target.value)} />
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('匹配范围')}</label>
            <select className="input-field" value={field} onChange={(e) => setField(e.target.value as MailRule['matchField'])}>
              <option value="any">{t('任意字段')}</option>
              <option value="from">{t('发件人')}</option>
              <option value="subject">{t('主题')}</option>
              <option value="body">{t('正文/摘要')}</option>
            </select>
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>{t('执行动作')}</label>
            <select className="input-field" value={action} onChange={(e) => setAction(e.target.value as MailRule['action'])}>
              <option value="mark_read">{t('标为已读')}</option>
              <option value="star">{t('添加星标')}</option>
              <option value="archive">{t('自动归档')}</option>
              <option value="delete">{t('移入废纸篓')}</option>
            </select>
          </div>
          <button type="button" className="btn btn-primary" onClick={() => void addRule()}>
            <Plus size={14} /> {t('添加')}
          </button>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {rules.length === 0 ? (
            <div className="card" style={{ textAlign: 'center', padding: 36, color: 'var(--ink-3)' }}>
              <Filter size={26} style={{ opacity: 0.4, marginBottom: 6 }} />
              <div>
                {tr(
                  `暂无自动规则（支持覆盖 ${accounts.length} 个邮箱账号）`,
                  `No auto rules yet (applies across ${accounts.length} account${accounts.length === 1 ? '' : 's'})`,
                  `自動ルールはまだありません（${accounts.length} アカウントに適用可能）`,
                )}
              </div>
            </div>
          ) : (
            rules.map((r) => (
              <div key={r.id} className="card" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
                <div>
                  <div style={{ fontWeight: 600, fontSize: 14 }}>{r.name}</div>
                  <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 2 }}>
                    {tr(
                      `当 [${fieldLabel(r.matchField)}] 包含「${r.matchKeyword}」 → 执行 [${actionLabel(r.action)}]`,
                      `When [${fieldLabel(r.matchField)}] contains "${r.matchKeyword}" → ${actionLabel(r.action)}`,
                      `[${fieldLabel(r.matchField)}] に「${r.matchKeyword}」を含む場合 → [${actionLabel(r.action)}]`,
                    )}
                  </div>
                </div>
                <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                  <input
                    type="checkbox"
                    checked={r.isEnabled}
                    onChange={async (e) => {
                      await api.saveRule({ ...r, isEnabled: e.target.checked });
                      reload();
                    }}
                  />
                  <button
                    type="button"
                    className="btn-icon btn-danger"
                    onClick={async () => {
                      await api.deleteRule(r.id);
                      reload();
                    }}
                  >
                    <Trash2 size={14} />
                  </button>
                </div>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
};

// 3. Contacts
const ContactsTool: React.FC<{
  onComposeWith: (opts: { to?: string }) => void;
  onToast: (m: string) => void;
  onRefreshMail: () => void;
}> = ({ onComposeWith, onToast, onRefreshMail }) => {
  const { t, tr } = useI18n();
  const [contacts, setContacts] = useState<ContactSummary[]>([]);
  const [q, setQ] = useState('');

  const reload = () => void api.getContacts().then(setContacts).catch(() => setContacts([]));
  useEffect(reload, []);

  const filtered = contacts.filter((c) => `${c.name} ${c.address}`.toLowerCase().includes(q.toLowerCase()));

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('智能通讯录')}</h2>
          <p>{t('自动汇总历史往来联系人，支持标记 VIP 与一键写信。')}</p>
        </div>
        <input className="input-field" style={{ width: 220 }} placeholder={t('搜索联系人姓名或邮箱...')} value={q} onChange={(e) => setQ(e.target.value)} />
      </div>
      <div className="tool-content" style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(280px, 1fr))', gap: 12 }}>
        {filtered.map((c) => (
          <div key={c.address} className="card" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontWeight: 600, fontSize: 13.5, display: 'flex', alignItems: 'center', gap: 6 }}>
                <Users size={13} style={{ color: 'var(--accent)' }} />
                <span>{c.name || c.address}</span>
              </div>
              <div style={{ fontSize: 12, color: 'var(--ink-2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{c.address}</div>
              <div style={{ fontSize: 11, color: 'var(--ink-3)', marginTop: 2 }}>
                {tr(`往来 ${c.messageCount} 封邮件`, `${c.messageCount} email${c.messageCount === 1 ? '' : 's'}`, `${c.messageCount} 件のメール`)}
              </div>
            </div>
            <div style={{ display: 'flex', gap: 4 }}>
              <button
                type="button"
                className="btn-icon"
                title={t('切换 VIP')}
                onClick={async () => {
                  const isVip = await api.toggleVIPContact(c.address);
                  reload();
                  onRefreshMail();
                  onToast(isVip ? t('已标记为 VIP 联系人') : t('已取消 VIP'));
                }}
              >
                <Star size={14} fill={c.isVip ? '#f59e0b' : 'none'} color={c.isVip ? '#f59e0b' : 'currentColor'} />
              </button>
              <button type="button" className="btn" onClick={() => onComposeWith({ to: c.address })}>
                <PenSquare size={12} /> {t('写信')}
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};

// 4. Templates
const TemplatesTool: React.FC<{
  onComposeWith: (opts: { subject?: string; body?: string }) => void;
  onToast: (m: string) => void;
  onRefreshMail: () => void;
}> = ({ onComposeWith, onToast, onRefreshMail }) => {
  const { t, tr } = useI18n();
  const [templates, setTemplates] = useState<MailTemplate[]>([]);
  const [name, setName] = useState('');
  const [subject, setSubject] = useState('');
  const [body, setBody] = useState('');

  const reload = () => void api.getTemplates().then(setTemplates).catch(() => setTemplates([]));
  useEffect(reload, []);

  const saveNew = async () => {
    if (!name.trim() || !subject.trim()) return;
    await api.saveTemplate({ id: '', name: name.trim(), category: t('自定义'), subject: subject.trim(), body, isBuiltIn: false });
    setName('');
    setSubject('');
    setBody('');
    reload();
    onRefreshMail();
    onToast(t('已保存新模板'));
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('发送模板')}</h2>
          <p>
            {tr(
              '内置 6 套高频职场与英文邮件模板，支持 {{日期}} {{发件人}} {{收件人}} 变量自动替换。',
              'Includes 6 ready-to-use templates with automatic {{date}}, {{sender}}, and {{recipient}} variables.',
              'よく使うビジネスメールテンプレートを6種収録。{{date}} {{sender}} {{recipient}} 変数を自動置換します。',
            )}
          </p>
        </div>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="card" style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          <strong style={{ fontSize: 13.5 }}>{t('新建自定义模板')}</strong>
          <div style={{ display: 'grid', gridTemplateColumns: '220px 1fr', gap: 8 }}>
            <input className="input-field" placeholder={t('模板名称（如 客户报价单）')} value={name} onChange={(e) => setName(e.target.value)} />
            <input className="input-field" placeholder={t('主题模板（支持 {{日期}} / {{发件人}}）')} value={subject} onChange={(e) => setSubject(e.target.value)} />
          </div>
          <textarea className="input-field" rows={3} placeholder={t('正文模板内容...')} value={body} onChange={(e) => setBody(e.target.value)} />
          <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
            <button type="button" className="btn btn-primary" onClick={() => void saveNew()}>
              <Plus size={13} /> {t('保存模板')}
            </button>
          </div>
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(310px, 1fr))', gap: 12 }}>
          {templates.map((tpl) => (
            <div key={tpl.id} className="card" style={{ display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: 10 }}>
              <div>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <strong style={{ fontSize: 14, display: 'flex', alignItems: 'center', gap: 6 }}>
                    <FileCode2 size={14} style={{ color: 'var(--accent)' }} /> {tpl.name}
                  </strong>
                  <span style={{ fontSize: 11, color: 'var(--ink-3)' }}>{tpl.category}</span>
                </div>
                <div style={{ fontSize: 12.5, fontWeight: 500, marginTop: 6 }}>{tpl.subject}</div>
                <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 4, whiteSpace: 'pre-wrap', maxHeight: 72, overflow: 'hidden' }}>
                  {tpl.body}
                </div>
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <button
                  type="button"
                  className="btn btn-primary"
                  onClick={() => onComposeWith({ subject: tpl.subject, body: tpl.body })}
                >
                  {t('使用此模板写信')}
                </button>
                {!tpl.isBuiltIn && (
                  <button type="button" className="btn-icon btn-danger" onClick={async () => { await api.deleteTemplate(tpl.id); reload(); onRefreshMail(); }}>
                    <Trash2 size={14} />
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};

// 5. 8-Theme Interactive Gallery + Language Selector + Privacy Lock Settings
const ThemeGalleryTool: React.FC<{
  prefs: AppPreferences;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
  onSwitchLanguage: (lang: AppLanguagePref) => void;
  onToast: (m: string) => void;
  onRefreshMail: () => void;
}> = ({ prefs, onUpdatePrefs, onSwitchLanguage, onToast, onRefreshMail }) => {
  const { t, tr, pref: langPref, lang } = useI18n();
  const [pinDraft, setPinDraft] = useState('');
  const sysDetected = LANGUAGE_LABELS[resolveSystemLang()];

  const langChoices: Array<{ id: AppLanguagePref; title: string; sub: string }> = [
    { id: 'system', title: t('跟随系统'), sub: sysDetected },
    { id: 'zh-Hans', title: '简体中文', sub: 'Simplified Chinese' },
    { id: 'en', title: 'English', sub: 'English (US)' },
    { id: 'ja', title: '日本語', sub: 'Japanese' },
  ];

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('主题外观与隐私偏好')}</h2>
          <p>{t('8 套全界面氛围主题 × 浅色 / 深色 / 跟随系统实时切换。')}</p>
        </div>
        <div style={{ display: 'flex', gap: 6 }}>
          {(
            [
              ['system', t('跟随系统')],
              ['light', t('浅色模式')],
              ['dark', t('深色模式')],
            ] as const
          ).map(([mode, lbl]) => (
            <button
              key={mode}
              type="button"
              className={`btn ${prefs.appearance === mode ? 'btn-primary' : ''}`}
              onClick={() => onUpdatePrefs({ appearance: mode })}
            >
              {lbl}
            </button>
          ))}
        </div>
      </div>

      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
        {/* Language & Region Selector Card */}
        <div className="card" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          <div>
            <strong style={{ fontSize: 14.5, display: 'flex', alignItems: 'center', gap: 6 }}>
              <Globe size={15} style={{ color: 'var(--accent)' }} /> {t('语言与地区')}
            </strong>
            <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 3 }}>
              {t('默认自动跟随系统语言，支持简体中文、English、日本語即时无缝切换（同步更新托盘菜单）。')}
            </div>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(170px, 1fr))', gap: 10 }}>
            {langChoices.map((opt) => {
              const active = langPref === opt.id;
              return (
                <button
                  key={opt.id}
                  type="button"
                  onClick={() => onSwitchLanguage(opt.id)}
                  style={{
                    padding: '10px 12px',
                    borderRadius: 10,
                    border: `${active ? 2 : 1}px solid ${active ? 'var(--accent)' : 'var(--hairline)'}`,
                    background: active ? 'var(--accent-soft)' : 'var(--bg-paper)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    textAlign: 'left',
                    transition: 'border-color 0.14s ease, background 0.14s ease',
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 700, fontSize: 13.5, color: active ? 'var(--accent)' : 'var(--ink)' }}>{opt.title}</div>
                    <div style={{ fontSize: 11, color: 'var(--ink-3)', marginTop: 1 }}>{opt.sub}</div>
                  </div>
                  {active && <Check size={15} style={{ color: 'var(--accent)' }} />}
                </button>
              );
            })}
          </div>
        </div>

        {/* 8-Theme Interactive Gallery */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(220px, 1fr))', gap: 14 }}>
          {CURATED_THEMES.map((th) => {
            const active = prefs.visualVibe === th.id;
            const txt = getThemeText(th, lang);
            return (
              <button
                key={th.id}
                type="button"
                onClick={() => onUpdatePrefs({ visualVibe: th.id as VisualVibeId })}
                className="card"
                style={{
                  textAlign: 'left',
                  borderWidth: active ? 2 : 1,
                  borderColor: active ? 'var(--accent)' : 'var(--hairline)',
                  display: 'flex',
                  flexDirection: 'column',
                  gap: 10,
                }}
              >
                <div style={{ display: 'flex', height: 54, borderRadius: 10, overflow: 'hidden', border: '1px solid var(--hairline)' }}>
                  <div style={{ width: '28%', background: th.light.sidebar }} />
                  <div style={{ width: '34%', background: th.light.list }} />
                  <div style={{ flex: 1, background: th.light.paper, position: 'relative' }}>
                    <div style={{ position: 'absolute', right: 8, bottom: 8, width: 14, height: 14, borderRadius: '50%', background: th.light.accent }} />
                  </div>
                </div>
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
                  <div>
                    <div style={{ fontWeight: 700, fontSize: 14, display: 'flex', alignItems: 'center', gap: 6 }}>
                      <Palette size={13} style={{ color: th.light.accent }} /> {txt.name}
                    </div>
                    <div style={{ fontSize: 11.5, color: 'var(--ink-2)', marginTop: 2 }}>{txt.subtitle}</div>
                  </div>
                  {active && <Check size={16} style={{ color: 'var(--accent)' }} />}
                </div>
              </button>
            );
          })}
        </div>

        {/* Background Run, Sync & Privacy Lock */}
        <div className="card" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          <strong style={{ fontSize: 14.5, display: 'flex', alignItems: 'center', gap: 6 }}>
            <Lock size={15} style={{ color: 'var(--accent)' }} /> {t('后台运行、同步与隐私保护')}
          </strong>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{t('关闭窗口时最小化到 Windows 系统托盘继续后台收信（推荐开启）')}</span>
            <input type="checkbox" checked={prefs.closeToTray} onChange={(e) => onUpdatePrefs({ closeToTray: e.target.checked })} />
          </label>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{tr('Windows 开机自动启动（静默驻留系统托盘）', 'Launch at Windows startup (minimized to tray)', 'Windows 起動時に自動起動（トレイに最小化）')}</span>
            <input
              type="checkbox"
              checked={Boolean(prefs.autoStart)}
              onChange={(e) => onUpdatePrefs({ autoStart: e.target.checked })}
            />
          </label>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{tr('撤销发送倒计时（点击发送后可反悔撤回）', 'Undo Send delay (cancel after clicking Send)', '送信取り消し猶予時間')}</span>
            <select
              className="input-field"
              style={{ width: 165 }}
              value={prefs.undoSendDelay ?? 5}
              onChange={(e) => onUpdatePrefs({ undoSendDelay: Number(e.target.value) })}
            >
              <option value={0}>{tr('关闭（立即发送）', 'Off (Send immediately)', 'オフ（即時送信）')}</option>
              <option value={5}>{tr('5 秒（推荐）', '5 seconds (Recommended)', '5秒（推奨）')}</option>
              <option value={10}>{tr('10 秒', '10 seconds', '10秒')}</option>
            </select>
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{t('自动轮询收信间隔（除实时 IMAP IDLE 外）')}</span>
            <select
              className="input-field"
              style={{ width: 165 }}
              value={prefs.autoSyncInterval}
              onChange={(e) => onUpdatePrefs({ autoSyncInterval: Number(e.target.value) })}
            >
              <option value={0}>{t('仅手动同步')}</option>
              <option value={1}>{t('每 1 分钟')}</option>
              <option value={3}>{t('每 3 分钟（推荐）')}</option>
              <option value={5}>{t('每 5 分钟')}</option>
              <option value={15}>{t('每 15 分钟')}</option>
            </select>
          </div>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{t('拦截营销邮件隐藏追踪像素（推荐开启）')}</span>
            <input type="checkbox" checked={prefs.blockTrackers} onChange={(e) => onUpdatePrefs({ blockTrackers: e.target.checked })} />
          </label>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{t('默认屏蔽所有外部远程图片')}</span>
            <input type="checkbox" checked={prefs.blockRemoteImages} onChange={(e) => onUpdatePrefs({ blockRemoteImages: e.target.checked })} />
          </label>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>{t('启动 UniMail 时需要输入隐私密码解锁（默认关闭）')}</span>
            <input type="checkbox" checked={prefs.lockOnLaunch} onChange={(e) => onUpdatePrefs({ lockOnLaunch: e.target.checked })} />
          </label>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
            <input
              type="password"
              className="input-field"
              style={{ maxWidth: 260 }}
              placeholder={t('设置或清除隐私解锁 PIN（留空清除）')}
              value={pinDraft}
              onChange={(e) => setPinDraft(e.target.value)}
            />
            <button
              type="button"
              className="btn"
              onClick={async () => {
                const nextPin = pinDraft;
                await api.setPrivacyPIN(nextPin);
                setPinDraft('');
                onRefreshMail();
                onToast(nextPin ? t('已保存本地隐私密码') : t('已清除隐私密码'));
              }}
            >
              {t('更新 PIN')}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};

// 6. Storage & OneDrive Backup
const StorageBackupTool: React.FC<{ onToast: (m: string) => void; onRefreshMail: () => void }> = ({ onToast, onRefreshMail }) => {
  const { t, tr } = useI18n();
  const [st, setSt] = useState<StorageStatus | null>(null);
  const [customPath, setCustomPath] = useState('');
  const [busy, setBusy] = useState(false);
  const reload = () => void api.getStorageStatus().then(setSt).catch(() => setSt(null));
  useEffect(reload, []);

  const runMigrate = async (fn: () => Promise<string>, successPrefix: string) => {
    setBusy(true);
    try {
      const dir = await fn();
      if (dir) {
        reload();
        onRefreshMail();
        onToast(
          tr(
            `${successPrefix}：${dir}（已即时生效，无需重启）`,
            `${successPrefix}: ${dir} (active immediately, no restart needed)`,
            `${successPrefix}：${dir}（即時適用・再起動不要）`,
          ),
        );
      }
    } catch (e) {
      onToast(tr(`迁移失败：${String(e)}`, `Migration failed: ${String(e)}`, `移行に失敗しました：${String(e)}`));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('邮件存储路径与本地备份')}</h2>
          <p>{t('自由指定邮件数据库与加密凭据存放路径（支持 D 盘、移动硬盘或 OneDrive），切换立即生效。')}</p>
        </div>
        <button type="button" className="btn" onClick={() => void api.openDataFolder()}>
          <FolderOpen size={14} /> {t('在资源管理器打开')}
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>{t('当前活跃存储目录')}</div>
          <div style={{ fontFamily: 'ui-monospace, Consolas, monospace', fontSize: 13, marginTop: 4, wordBreak: 'break-all', fontWeight: 600 }}>
            {st?.activeDir || t('加载中…')}
          </div>
          <div style={{ display: 'flex', gap: 18, marginTop: 10, fontSize: 12.5, color: 'var(--ink-2)' }}>
            <span>{tr(`账号：${st?.accountCount ?? 0}`, `Accounts: ${st?.accountCount ?? 0}`, `アカウント：${st?.accountCount ?? 0}`)}</span>
            <span>{tr(`邮件：${st?.messageCount ?? 0}`, `Emails: ${st?.messageCount ?? 0}`, `メール：${st?.messageCount ?? 0}`)}</span>
            <span>{tr(`附件：${st?.attachmentCount ?? 0}`, `Attachments: ${st?.attachmentCount ?? 0}`, `添付：${st?.attachmentCount ?? 0}`)}</span>
            <span>{tr(`数据库体积：${st?.databaseSizeKB ?? 0} KB`, `Database: ${st?.databaseSizeKB ?? 0} KB`, `DBサイズ：${st?.databaseSizeKB ?? 0} KB`)}</span>
          </div>

          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 14 }}>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy}
              onClick={() => void runMigrate(() => api.chooseAndMigrateStorageDir(), tr('已迁移邮件存储目录至', 'Migrated storage directory to', '保存先を移行しました'))}
            >
              <FolderOpen size={13} /> {t('浏览选择新目录并迁移')}
            </button>
            <button
              type="button"
              className="btn"
              disabled={busy}
              onClick={() => void runMigrate(() => api.useOneDriveStorage(), tr('已迁移至 OneDrive 目录', 'Migrated to OneDrive', 'OneDrive へ移行しました'))}
            >
              <Cloud size={13} /> {t('迁移至 OneDrive')}
            </button>
            <button
              type="button"
              className="btn"
              disabled={busy}
              onClick={() => void runMigrate(() => api.resetStorageToDefault(), tr('已恢复默认存储目录', 'Reset to default directory', 'デフォルトに戻しました'))}
            >
              {t('恢复默认目录')}
            </button>
            <button
              type="button"
              className="btn"
              disabled={busy}
              onClick={async () => {
                setBusy(true);
                try {
                  const r = await api.compactDatabase();
                  reload();
                  const fmt = (n: number) => (n >= 1048576 ? `${(n / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(n / 1024))} KB`);
                  onToast(
                    r.savedBytes > 10240
                      ? tr(`数据库已压缩优化，释放 ${fmt(r.savedBytes)}（当前 ${fmt(r.afterBytes)}）`, `Database compacted, reclaimed ${fmt(r.savedBytes)} (now ${fmt(r.afterBytes)})`, `データベースを最適化し ${fmt(r.savedBytes)} を解放しました（現在 ${fmt(r.afterBytes)}）`)
                      : tr(`数据库已完成 WAL 合并与优化（当前 ${fmt(r.afterBytes)}）`, `Database WAL checkpointed and optimized (now ${fmt(r.afterBytes)})`, `WAL 統合と最適化が完了しました（現在 ${fmt(r.afterBytes)}）`),
                  );
                } catch (e) {
                  onToast(tr(`压缩优化失败：${String(e)}`, `Compaction failed: ${String(e)}`, `最適化に失敗しました：${String(e)}`));
                } finally {
                  setBusy(false);
                }
              }}
            >
              <HardDrive size={13} /> {tr('压缩优化数据库', 'Compact Database', 'DB を最適化')}
            </button>
          </div>

          <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
            <input
              className="input-field"
              placeholder={t('也可以直接输入目标目录路径，例如 D:\\UniMailData')}
              value={customPath}
              onChange={(e) => setCustomPath(e.target.value)}
            />
            <button
              type="button"
              className="btn"
              disabled={busy || !customPath.trim()}
              onClick={() =>
                void runMigrate(async () => {
                  const res = await api.migrateStorageDirTo(customPath.trim());
                  setCustomPath('');
                  return res;
                }, tr('已迁移邮件存储目录至', 'Migrated storage directory to', '保存先を移行しました'))
              }
            >
              {t('指定路径迁移')}
            </button>
          </div>
        </div>

        <div className="card">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
            <strong style={{ fontSize: 13.5 }}>
              {tr(
                `原子快照备份与一键恢复 (${st?.backups.length ?? 0})`,
                `Atomic Snapshots & Restore (${st?.backups.length ?? 0})`,
                `スナップショットバックアップと復元 (${st?.backups.length ?? 0})`,
              )}
            </strong>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy}
              onClick={async () => {
                const p = await api.createBackupNow();
                reload();
                onToast(tr(`已创建备份快照：${p}`, `Backup created: ${p}`, `バックアップを作成しました：${p}`));
              }}
            >
              <HardDrive size={13} /> {t('立即创建备份快照')}
            </button>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {!st?.backups.length ? (
              <div style={{ fontSize: 12.5, color: 'var(--ink-3)' }}>{t('暂未创建本地快照备份')}</div>
            ) : (
              st.backups.map((b) => (
                <div
                  key={b}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 10,
                    padding: '7px 10px',
                    borderRadius: 8,
                    background: 'var(--bg-list)',
                    border: '1px solid var(--hairline)',
                  }}
                >
                  <span style={{ fontSize: 12, fontFamily: 'ui-monospace, Consolas, monospace', color: 'var(--ink-2)', wordBreak: 'break-all' }}>
                    {b}
                  </span>
                  <button
                    type="button"
                    className="btn"
                    disabled={busy}
                    onClick={async () => {
                      setBusy(true);
                      try {
                        await api.restoreBackupNow(b);
                        reload();
                        onRefreshMail();
                        onToast(t('已从备份快照恢复全部邮件与账号数据'));
                      } catch (e) {
                        onToast(tr(`恢复失败：${String(e)}`, `Restore failed: ${String(e)}`, `復元に失敗しました：${String(e)}`));
                      } finally {
                        setBusy(false);
                      }
                    }}
                  >
                    {t('恢复此备份')}
                  </button>
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </div>
  );
};

// 7. Native MCP Setup
const MCPSetupTool: React.FC<{ mcpInfo: MCPInfo; onToast: (m: string) => void }> = ({ mcpInfo, onToast }) => {
  const { t, tr } = useI18n();
  const [copied, setCopied] = useState(false);

  const copyCfg = () => {
    void navigator.clipboard.writeText(mcpInfo.configJson);
    setCopied(true);
    onToast(t('已复制 MCP JSON 配置'));
    setTimeout(() => setCopied(false), 1800);
  };

  const mcpTools: Array<[string, string]> = [
    ['list_accounts', tr('列出所有邮箱账号与未读统计', 'List all mail accounts & unread counts', '全アカウントと未読件数を一覧表示')],
    ['list_messages', tr('按文件夹/未读/星标列出邮件', 'List emails by folder, unread, or starred', 'フォルダ・未読・スター別にメール一覧')],
    ['search_messages', tr('跨邮箱全文搜索主题/正文/验证码', 'Full-text search across all accounts & OTPs', '全アカウント横断で件名・本文・認証コードを検索')],
    ['read_message', tr('读取正文并自动提取验证码与金额', 'Read body & auto-extract OTPs and amounts', '本文を読み取り認証コードや金額を自動抽出')],
    ['sync_accounts', tr('实时触发 IMAP 同步', 'Trigger live IMAP sync', 'リアルタイム IMAP 同期を実行')],
    ['send_email', tr('直接通过原生 SMTP 发送邮件', 'Send email directly via native SMTP', 'ネイティブ SMTP でメールを直接送信')],
    ['mark_messages', tr('批量标已读/星标/归档/删除', 'Batch mark read, star, archive, or delete', '一括で既読・スター・アーカイブ・削除')],
    ['list_templates', tr('读取全部内置与自定义发信模板', 'List built-in & custom email templates', '組み込み・カスタムテンプレート一覧')],
    ['save_template', tr('创建或更新发信模板', 'Create or update an email template', 'テンプレートを作成または更新')],
    ['delete_template', tr('删除指定发信模板', 'Delete a specific template', '指定テンプレートを削除')],
    ['set_email_label', tr('为邮件设置或清除自定义标签', 'Set or clear a custom email label', 'メールのカスタムラベルを設定/解除')],
    ['set_email_snooze', tr('设置邮件待办提醒时间', 'Schedule a reminder / snooze time', 'リマインダー / スヌーズ時刻を設定')],
    ['set_email_note', tr('添加或编辑邮件私人备注', 'Add or edit a private email note', 'プライベートメモを追加・編集')],
    ['list_todo_emails', tr('汇总列出所有待办/提醒/备注邮件', 'List all labeled, snoozed & noted emails', 'ラベル・リマインダー・メモ付きメール一覧')],
  ];

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('原生 MCP · AI Agent 接入')}</h2>
          <p>{t('安装包原生内置零依赖 unimail-mcp.exe，在本地通过标准 stdio 协议向 AI 客户端安全开放 14 个邮件工具。')}</p>
        </div>
        <button type="button" className="btn btn-primary" onClick={copyCfg}>
          {copied ? <Check size={14} /> : <Copy size={14} />}
          <span>{copied ? t('已复制 JSON') : t('一键复制配置')}</span>
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card">
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 8 }}>
            <strong style={{ fontSize: 13.5, display: 'flex', alignItems: 'center', gap: 6 }}>
              <Cpu size={14} style={{ color: 'var(--accent)' }} /> {t('Claude Desktop / Cursor / Antigravity / Codex 配置')}
            </strong>
            <span style={{ fontSize: 11.5, color: '#16a34a', fontWeight: 600 }}>
              {tr(`已内置 ${mcpInfo.toolCount} 个原生工具`, `${mcpInfo.toolCount} Built-in Tools`, `${mcpInfo.toolCount} 個のツール内蔵`)}
            </span>
          </div>
          <pre
            style={{
              background: '#141416',
              color: '#e5e5ea',
              padding: 14,
              borderRadius: 10,
              fontSize: 12.5,
              overflowX: 'auto',
              fontFamily: 'ui-monospace, "Cascadia Code", Consolas, monospace',
            }}
          >
            {mcpInfo.configJson}
          </pre>
          <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 8 }}>
            {tr(`可执行路径：${mcpInfo.binaryPath}`, `Executable: ${mcpInfo.binaryPath}`, `実行パス：${mcpInfo.binaryPath}`)}
          </div>
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(240px, 1fr))', gap: 10 }}>
          {mcpTools.map(([toolName, desc]) => (
            <div key={toolName} className="card" style={{ padding: '10px 12px' }}>
              <code style={{ color: 'var(--accent)', fontWeight: 700, fontSize: 12 }}>{toolName}</code>
              <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 3 }}>{desc}</div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};

// 8. Help Center, Windows Shortcuts & Software Update Check
const HelpCenterTool: React.FC<{
  appVersion: string;
  updateResult?: UpdateCheckResult | null;
  updateProgress?: UpdateProgress | null;
  onToast: (m: string) => void;
  onUpdateNotice: (dlg: { title: string; body: string; isError?: boolean }) => void;
}> = ({ appVersion, updateResult, updateProgress, onToast, onUpdateNotice }) => {
  const { t, tr } = useI18n();
  const [checking, setChecking] = useState(false);
  const [installing, setInstalling] = useState(false);
  const [updateMsg, setUpdateMsg] = useState<string | null>(null);
  const [pendingRelease, setPendingRelease] = useState<{ version: string; downloadUrl: string; sha256?: string; notes?: string } | null>(null);

  const effectiveRelease = pendingRelease ?? (updateResult?.hasUpdate ? updateResult.release ?? null : null);
  const isReady = Boolean(updateResult?.readyToRestart);
  const isStaging = Boolean(!isReady && updateProgress && (updateProgress.stage === 'downloading' || updateProgress.stage === 'verifying' || updateProgress.stage === 'extracting'));
  const pct = updateProgress ? Math.min(100, Math.max(0, updateProgress.percent || 0)) : 0;
  const fmtMB = (b: number) => (b / (1024 * 1024)).toFixed(1);

  const checkNow = async () => {
    setChecking(true);
    try {
      const res = await api.checkForUpdates();
      const localizedMsg = res.hasUpdate && res.release
        ? tr(
            `发现新版本 UniMail v${res.release.version} (Build ${res.release.build})`,
            `New version available: UniMail v${res.release.version} (Build ${res.release.build})`,
            `新バージョン利用可能：UniMail v${res.release.version} (Build ${res.release.build})`,
          )
        : tr(
            `当前已是最新版本（v${res.currentVersion} Build ${res.currentBuild}）`,
            `You're up to date (v${res.currentVersion} Build ${res.currentBuild})`,
            `最新バージョンです（v${res.currentVersion} Build ${res.currentBuild}）`,
          );
      setUpdateMsg(localizedMsg);
      setPendingRelease(res.hasUpdate && res.release ? res.release : null);
      if (res.hasUpdate && res.release) {
        onToast(localizedMsg);
      } else {
        onUpdateNotice({
          title: tr('当前已是最新版本', "You're Up to Date", '最新バージョンです'),
          body: tr(
            `UniMail v${res.currentVersion}（Build ${res.currentBuild}）已是最新版本，无需更新。`,
            `UniMail v${res.currentVersion} (Build ${res.currentBuild}) is currently the newest version available.`,
            `UniMail v${res.currentVersion}（Build ${res.currentBuild}）は最新バージョンです。更新は不要です。`,
          ),
        });
      }
    } catch (e) {
      const msg = tr(`检查更新失败：${String(e)}`, `Update check failed: ${String(e)}`, `アップデート確認に失敗：${String(e)}`);
      setUpdateMsg(msg);
      onUpdateNotice({
        title: tr('检查更新失败', 'Update Check Failed', 'アップデート確認失敗'),
        body: msg,
        isError: true,
      });
    } finally {
      setChecking(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>{t('帮助中心、快捷键与软件更新')}</h2>
          <p>
            {tr(
              `UniMail for Windows v${appVersion} · 纯原生 Go + Edge WebView2 架构`,
              `UniMail for Windows v${appVersion} · Native Go + Edge WebView2 Architecture`,
              `UniMail for Windows v${appVersion} · ネイティブ Go + Edge WebView2 アーキテクチャ`,
            )}
          </p>
        </div>
        <button type="button" className="btn btn-primary" disabled={checking} onClick={() => void checkNow()}>
          {checking ? t('检查中…') : t('立即检查更新')}
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card" style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
            <div>
              <strong style={{ fontSize: 13.5 }}>{t('自动更新状态')}</strong>
              <div style={{ fontSize: 12.5, color: 'var(--ink-2)', marginTop: 3, fontVariantNumeric: 'tabular-nums' }}>
                {isReady && effectiveRelease
                  ? tr(
                      `UniMail v${effectiveRelease.version} 已下载就绪，重启即可生效`,
                      `UniMail v${effectiveRelease.version} is ready — restart to update`,
                      `UniMail v${effectiveRelease.version} の準備完了（再起動で適用）`,
                    )
                  : isStaging && updateProgress
                    ? updateProgress.stage === 'verifying'
                      ? tr(`正在校验安装包完整性 (SHA-256)… ${pct}%`, `Verifying SHA-256… ${pct}%`, `SHA-256 検証中… ${pct}%`)
                      : updateProgress.stage === 'extracting'
                        ? tr(`正在解压更新包… ${pct}%`, `Preparing update package… ${pct}%`, `更新パッケージを展開中… ${pct}%`)
                        : updateProgress.totalBytes > 0
                          ? tr(
                              `正在下载更新包 · ${pct}% (${fmtMB(updateProgress.bytesDownloaded)} / ${fmtMB(updateProgress.totalBytes)} MB)`,
                              `Downloading update · ${pct}% (${fmtMB(updateProgress.bytesDownloaded)} / ${fmtMB(updateProgress.totalBytes)} MB)`,
                              `ダウンロード中 · ${pct}% (${fmtMB(updateProgress.bytesDownloaded)} / ${fmtMB(updateProgress.totalBytes)} MB)`,
                            )
                          : tr(`正在下载更新包 · ${pct}%`, `Downloading update · ${pct}%`, `ダウンロード中 · ${pct}%`)
                    : updateMsg ?? t('已启用自动检测更新（启动时及每 6 小时自动检查官网最新版本）')}
              </div>
              {effectiveRelease?.notes && <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 2 }}>{effectiveRelease.notes}</div>}
            </div>
            {effectiveRelease && (
              <button
                type="button"
                className="btn btn-primary"
                style={{
                  flexShrink: 0,
                  fontVariantNumeric: 'tabular-nums',
                  background: isReady ? '#16a34a' : undefined,
                }}
                disabled={installing || isStaging}
                onClick={async () => {
                  setInstalling(true);
                  try {
                    if (isReady) {
                      await api.applyStagedUpdateAndRestart();
                    } else {
                      await api.downloadAndInstallUpdate(effectiveRelease.downloadUrl, effectiveRelease.sha256 ?? '');
                    }
                    onToast(tr('正在静默原地更新并自动重启 UniMail…', 'Applying update & restarting UniMail…', 'アップデートを適用して再起動中…'));
                  } catch (e) {
                    onToast(tr(`更新失败：${String(e)}`, `Update failed: ${String(e)}`, `アップデート失敗：${String(e)}`));
                  } finally {
                    setInstalling(false);
                  }
                }}
              >
                {installing
                  ? tr('正在重启更新…', 'Restarting…', '再起動中…')
                  : isStaging
                    ? tr(`下载中 ${pct}%`, `Downloading ${pct}%`, `ダウンロード中 ${pct}%`)
                    : isReady
                      ? tr(`立即重启更新至 v${effectiveRelease.version}`, `Restart to Update v${effectiveRelease.version}`, `再起動して v${effectiveRelease.version} に更新`)
                      : tr(`更新并重启至 v${effectiveRelease.version}`, `Update & Restart to v${effectiveRelease.version}`, `v${effectiveRelease.version} に更新して再起動`)}
              </button>
            )}
          </div>
          {isStaging && (
            <div style={{ width: '100%', height: 6, borderRadius: 99, background: 'rgba(128,128,138,0.16)', overflow: 'hidden' }}>
              <div
                style={{
                  width: `${Math.max(3, pct)}%`,
                  height: '100%',
                  background: 'var(--accent)',
                  borderRadius: 99,
                  transition: 'width 0.14s ease-out',
                }}
              />
            </div>
          )}
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(300px, 1fr))', gap: 14 }}>
          <div className="card">
            <strong style={{ fontSize: 14, display: 'flex', alignItems: 'center', gap: 6, marginBottom: 10 }}>
              <HelpCircle size={15} style={{ color: 'var(--accent)' }} /> {t('单键高效操作')}
            </strong>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
              {[
                ['j / k / ↑ / ↓', t('下一封 / 上一封邮件')],
                ['c', t('撰写新邮件 (单键)')],
                ['r / a / f', t('回复 / 全部回复 / 转发')],
                ['e', t('归档当前邮件')],
                ['s', t('切换星标')],
                ['u', t('切换已读 / 未读')],
                ['/', t('聚焦搜索框')],
                ['?', t('显示或关闭此快捷键指南')],
                ['Esc', t('关闭弹窗或清除搜索')],
              ].map(([k, d]) => (
                <div key={k} style={{ display: 'flex', justifyContent: 'space-between', borderBottom: '1px solid var(--hairline)', paddingBottom: 6 }}>
                  <code style={{ fontWeight: 600, color: 'var(--accent)' }}>{k}</code>
                  <span style={{ color: 'var(--ink-2)' }}>{d}</span>
                </div>
              ))}
            </div>
          </div>

          <div className="card">
            <strong style={{ fontSize: 14, display: 'flex', alignItems: 'center', gap: 6, marginBottom: 10 }}>
              <HelpCircle size={15} style={{ color: 'var(--accent)' }} /> {t('全局快捷键')}
            </strong>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
              {[
                ['Ctrl + N', t('撰写新邮件')],
                ['Ctrl + K', t('呼出全局命令面板')],
                ['Ctrl + F', t('聚焦搜索框')],
                ['Ctrl + Alt + F', t('当前邮件正文内查找')],
                ['Ctrl + R', t('立即同步全部邮箱')],
                ['Ctrl + E', t('归档当前邮件')],
                ['Ctrl + Z', t('撤销删除 / 归档')],
                ['Ctrl + Shift + R', t('回复当前邮件')],
                ['Ctrl + Shift + F', t('转发当前邮件')],
                ['Ctrl + Shift + O', t('在独立窗口打开邮件')],
                ['Enter / Del', tr('独立窗口阅读 / 删除邮件', 'Pop out / Delete email', '別窓で開く / 削除')],
              ].map(([k, d]) => (
                <div key={k} style={{ display: 'flex', justifyContent: 'space-between', borderBottom: '1px solid var(--hairline)', paddingBottom: 6 }}>
                  <code style={{ fontWeight: 600, color: 'var(--accent)' }}>{k}</code>
                  <span style={{ color: 'var(--ink-2)' }}>{d}</span>
                </div>
              ))}
            </div>
          </div>

          <div className="card">
            <strong style={{ fontSize: 14, marginBottom: 10, display: 'block' }}>{t('隐私、后台与架构说明')}</strong>
            <ul style={{ paddingLeft: 18, fontSize: 13, color: 'var(--ink-2)', lineHeight: 1.8 }}>
              <li>{t('关闭窗口默认最小化到 Windows 系统托盘，保持 IMAP IDLE 实时收信；右键托盘图标可彻底退出。')}</li>
              <li>{t('零云端中转服务器：直连官方 IMAP / SMTP 与 OAuth 2.0，凭据本机 AES-256-GCM 加密。')}</li>
              <li>{t('深度兼容网易 163/126 RFC 2971 IMAP ID 握手与中文 GB18030 / GBK 解码。')}</li>
              <li>
                {tr(
                  '内置零依赖 unimail-mcp.exe，支持所有标准 stdio MCP AI 客户端。',
                  'Bundles zero-dependency unimail-mcp.exe compatible with all standard stdio MCP AI clients.',
                  '依存関係ゼロの unimail-mcp.exe を同梱し、標準 stdio MCP AI クライアントに対応します。',
                )}
              </li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  );
};
