import React, { useEffect, useState } from 'react';
import {
  Paperclip, Download, Filter, Plus, Play, Trash2, Users, Star, PenSquare,
  FileCode2, Palette, Check, HardDrive, FolderOpen, Cloud, Cpu, Copy, HelpCircle, Lock,
} from 'lucide-react';
import {
  AppPreferences, AttachmentCatalogItem, ContactSummary, MailAccount, MailRule,
  MailTemplate, MCPInfo, StorageStatus, VisualVibeId,
} from '../../types/mail';
import { CURATED_THEMES } from '../../themes/themes';
import { api } from '../../services/bridge';

interface ToolRouterProps {
  tool: 'attachments' | 'rules' | 'contacts' | 'templates' | 'themes' | 'storage' | 'mcp' | 'help';
  accounts: MailAccount[];
  prefs: AppPreferences;
  mcpInfo: MCPInfo;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
  onComposeWith: (opts: { to?: string; subject?: string; body?: string }) => void;
  onToast: (msg: string) => void;
  onRefreshMail: () => void;
}

export const WorkspaceTools: React.FC<ToolRouterProps> = ({
  tool,
  accounts,
  prefs,
  mcpInfo,
  onUpdatePrefs,
  onComposeWith,
  onToast,
  onRefreshMail,
}) => {
  switch (tool) {
    case 'attachments':
      return <AttachmentsTool onToast={onToast} />;
    case 'rules':
      return <RulesTool accounts={accounts} onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'contacts':
      return <ContactsTool onComposeWith={onComposeWith} onToast={onToast} />;
    case 'templates':
      return <TemplatesTool onComposeWith={onComposeWith} onToast={onToast} />;
    case 'themes':
      return <ThemeGalleryTool prefs={prefs} onUpdatePrefs={onUpdatePrefs} onToast={onToast} />;
    case 'storage':
      return <StorageBackupTool onToast={onToast} onRefreshMail={onRefreshMail} />;
    case 'mcp':
      return <MCPSetupTool mcpInfo={mcpInfo} onToast={onToast} />;
    case 'help':
      return <HelpCenterTool onToast={onToast} />;
  }
};

// 1. Attachment Center
const AttachmentsTool: React.FC<{ onToast: (m: string) => void }> = ({ onToast }) => {
  const [items, setItems] = useState<AttachmentCatalogItem[]>([]);
  const [cat, setCat] = useState('全部');
  const [q, setQ] = useState('');

  useEffect(() => {
    void api.getAttachmentCatalog().then(setItems).catch(() => setItems([]));
  }, []);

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
          <h2>附件中心</h2>
          <p>跨账号统一检索全部历史文档、图片与压缩包，一键保存到本机。</p>
        </div>
        <input className="input-field" style={{ width: 220 }} placeholder="搜索文件名或发件人..." value={q} onChange={(e) => setQ(e.target.value)} />
      </div>
      <div className="tool-content">
        <div style={{ display: 'flex', gap: 6, marginBottom: 14 }}>
          {['全部', '文档', '图片', '压缩包', '其他'].map((c) => (
            <button key={c} type="button" className={`filter-chip ${cat === c ? 'active' : ''}`} onClick={() => setCat(c)}>
              {c}
            </button>
          ))}
        </div>
        {filtered.length === 0 ? (
          <div className="card" style={{ textAlign: 'center', padding: 40, color: 'var(--ink-3)' }}>暂无匹配的邮件附件</div>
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
                    {att.senderName || att.senderAddress} · {(att.size / 1024).toFixed(1)} KB · {att.category}
                  </div>
                </div>
                <button
                  type="button"
                  className="btn"
                  onClick={async () => {
                    const dest = await api.saveAttachmentToDisk(att.id);
                    if (dest) onToast(`已保存到 ${dest}`);
                  }}
                >
                  <Download size={13} /> 保存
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
  const [rules, setRules] = useState<MailRule[]>([]);
  const [name, setName] = useState('');
  const [keyword, setKeyword] = useState('');
  const [field, setField] = useState<MailRule['matchField']>('any');
  const [action, setAction] = useState<MailRule['action']>('mark_read');

  const reload = () => void api.getRules().then(setRules).catch(() => setRules([]));
  useEffect(reload, []);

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
    onToast('已新增自动规则');
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>自动规则</h2>
          <p>收信时自动匹配关键词（逗号分隔多个条件），执行标已读、加星标、归档或删除。</p>
        </div>
        <button
          type="button"
          className="btn btn-primary"
          onClick={async () => {
            const n = await api.runRulesNow();
            onRefreshMail();
            onToast(`规则执行完成，共处理 ${n} 封邮件`);
          }}
        >
          <Play size={13} /> 立即执行全部规则
        </button>
      </div>

      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="card" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 140px 140px auto', gap: 10, alignItems: 'end' }}>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>规则名称</label>
            <input className="input-field" placeholder="例如：发票自动标星" value={name} onChange={(e) => setName(e.target.value)} />
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>关键词（逗号分隔）</label>
            <input className="input-field" placeholder="发票, 报销, invoice" value={keyword} onChange={(e) => setKeyword(e.target.value)} />
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>匹配范围</label>
            <select className="input-field" value={field} onChange={(e) => setField(e.target.value as MailRule['matchField'])}>
              <option value="any">任意字段</option>
              <option value="from">发件人</option>
              <option value="subject">主题</option>
              <option value="body">正文/摘要</option>
            </select>
          </div>
          <div>
            <label style={{ fontSize: 11.5, color: 'var(--ink-3)' }}>执行动作</label>
            <select className="input-field" value={action} onChange={(e) => setAction(e.target.value as MailRule['action'])}>
              <option value="mark_read">标为已读</option>
              <option value="star">添加星标</option>
              <option value="archive">自动归档</option>
              <option value="delete">移入废纸篓</option>
            </select>
          </div>
          <button type="button" className="btn btn-primary" onClick={() => void addRule()}>
            <Plus size={14} /> 添加
          </button>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {rules.length === 0 ? (
            <div className="card" style={{ textAlign: 'center', padding: 36, color: 'var(--ink-3)' }}>
              <Filter size={26} style={{ opacity: 0.4, marginBottom: 6 }} />
              <div>暂无自动规则（支持覆盖 {accounts.length} 个邮箱账号）</div>
            </div>
          ) : (
            rules.map((r) => (
              <div key={r.id} className="card" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
                <div>
                  <div style={{ fontWeight: 600, fontSize: 14 }}>{r.name}</div>
                  <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 2 }}>
                    当 [{r.matchField}] 包含 「{r.matchKeyword}」 → 执行 [{r.action}]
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
}> = ({ onComposeWith, onToast }) => {
  const [contacts, setContacts] = useState<ContactSummary[]>([]);
  const [q, setQ] = useState('');

  const reload = () => void api.getContacts().then(setContacts).catch(() => setContacts([]));
  useEffect(reload, []);

  const filtered = contacts.filter((c) => `${c.name} ${c.address}`.toLowerCase().includes(q.toLowerCase()));

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>智能通讯录</h2>
          <p>自动汇总历史往来联系人，支持标记 VIP 与一键写信。</p>
        </div>
        <input className="input-field" style={{ width: 220 }} placeholder="搜索联系人姓名或邮箱..." value={q} onChange={(e) => setQ(e.target.value)} />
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
              <div style={{ fontSize: 11, color: 'var(--ink-3)', marginTop: 2 }}>往来 {c.messageCount} 封邮件</div>
            </div>
            <div style={{ display: 'flex', gap: 4 }}>
              <button
                type="button"
                className="btn-icon"
                title="切换 VIP"
                onClick={async () => {
                  const isVip = await api.toggleVIPContact(c.address);
                  reload();
                  onToast(isVip ? '已标记为 VIP 联系人' : '已取消 VIP');
                }}
              >
                <Star size={14} fill={c.isVip ? '#f59e0b' : 'none'} color={c.isVip ? '#f59e0b' : 'currentColor'} />
              </button>
              <button type="button" className="btn" onClick={() => onComposeWith({ to: c.address })}>
                <PenSquare size={12} /> 写信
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
}> = ({ onComposeWith, onToast }) => {
  const [templates, setTemplates] = useState<MailTemplate[]>([]);
  const [name, setName] = useState('');
  const [subject, setSubject] = useState('');
  const [body, setBody] = useState('');

  const reload = () => void api.getTemplates().then(setTemplates).catch(() => setTemplates([]));
  useEffect(reload, []);

  const saveNew = async () => {
    if (!name.trim() || !subject.trim()) return;
    await api.saveTemplate({ id: '', name: name.trim(), category: '自定义', subject: subject.trim(), body, isBuiltIn: false });
    setName('');
    setSubject('');
    setBody('');
    reload();
    onToast('已保存新模板');
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>发送模板</h2>
          <p>内置 6 套高频职场与英文邮件模板，支持 {'{{日期}} {{发件人}} {{收件人}}'} 变量自动替换。</p>
        </div>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="card" style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          <strong style={{ fontSize: 13.5 }}>新建自定义模板</strong>
          <div style={{ display: 'grid', gridTemplateColumns: '220px 1fr', gap: 8 }}>
            <input className="input-field" placeholder="模板名称（如 客户报价单）" value={name} onChange={(e) => setName(e.target.value)} />
            <input className="input-field" placeholder="主题模板（支持 {{日期}} / {{发件人}}）" value={subject} onChange={(e) => setSubject(e.target.value)} />
          </div>
          <textarea className="input-field" rows={3} placeholder="正文模板内容..." value={body} onChange={(e) => setBody(e.target.value)} />
          <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
            <button type="button" className="btn btn-primary" onClick={() => void saveNew()}>
              <Plus size={13} /> 保存模板
            </button>
          </div>
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(310px, 1fr))', gap: 12 }}>
          {templates.map((t) => (
            <div key={t.id} className="card" style={{ display: 'flex', flexDirection: 'column', justifyContent: 'space-between', gap: 10 }}>
              <div>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <strong style={{ fontSize: 14, display: 'flex', alignItems: 'center', gap: 6 }}>
                    <FileCode2 size={14} style={{ color: 'var(--accent)' }} /> {t.name}
                  </strong>
                  <span style={{ fontSize: 11, color: 'var(--ink-3)' }}>{t.category}</span>
                </div>
                <div style={{ fontSize: 12.5, fontWeight: 500, marginTop: 6 }}>{t.subject}</div>
                <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 4, whiteSpace: 'pre-wrap', maxHeight: 72, overflow: 'hidden' }}>
                  {t.body}
                </div>
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <button
                  type="button"
                  className="btn btn-primary"
                  onClick={() => onComposeWith({ subject: t.subject, body: t.body })}
                >
                  使用此模板写信
                </button>
                {!t.isBuiltIn && (
                  <button type="button" className="btn-icon btn-danger" onClick={async () => { await api.deleteTemplate(t.id); reload(); }}>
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

// 5. 8-Theme Interactive Gallery + Privacy Lock Settings
const ThemeGalleryTool: React.FC<{
  prefs: AppPreferences;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
  onToast: (m: string) => void;
}> = ({ prefs, onUpdatePrefs, onToast }) => {
  const [pinDraft, setPinDraft] = useState('');

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>主题外观与隐私偏好</h2>
          <p>8 套全界面氛围主题 × 浅色 / 深色 / 跟随系统实时切换。</p>
        </div>
        <div style={{ display: 'flex', gap: 6 }}>
          {(
            [
              ['system', '跟随系统'],
              ['light', '浅色模式'],
              ['dark', '深色模式'],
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
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(220px, 1fr))', gap: 14 }}>
          {CURATED_THEMES.map((t) => {
            const active = prefs.visualVibe === t.id;
            return (
              <button
                key={t.id}
                type="button"
                onClick={() => onUpdatePrefs({ visualVibe: t.id as VisualVibeId })}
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
                  <div style={{ width: '28%', background: t.light.sidebar }} />
                  <div style={{ width: '34%', background: t.light.list }} />
                  <div style={{ flex: 1, background: t.light.paper, position: 'relative' }}>
                    <div style={{ position: 'absolute', right: 8, bottom: 8, width: 14, height: 14, borderRadius: '50%', background: t.light.accent }} />
                  </div>
                </div>
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
                  <div>
                    <div style={{ fontWeight: 700, fontSize: 14, display: 'flex', alignItems: 'center', gap: 6 }}>
                      <Palette size={13} style={{ color: t.light.accent }} /> {t.name}
                    </div>
                    <div style={{ fontSize: 11.5, color: 'var(--ink-2)', marginTop: 2 }}>{t.subtitle}</div>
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
            <Lock size={15} style={{ color: 'var(--accent)' }} /> 后台运行、同步与隐私保护
          </strong>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>关闭窗口时最小化到 Windows 系统托盘继续后台收信（推荐开启）</span>
            <input type="checkbox" checked={prefs.closeToTray} onChange={(e) => onUpdatePrefs({ closeToTray: e.target.checked })} />
          </label>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>自动轮询收信间隔（除实时 IMAP IDLE 外）</span>
            <select
              className="input-field"
              style={{ width: 140 }}
              value={prefs.autoSyncInterval}
              onChange={(e) => onUpdatePrefs({ autoSyncInterval: Number(e.target.value) })}
            >
              <option value={0}>仅手动同步</option>
              <option value={1}>每 1 分钟</option>
              <option value={3}>每 3 分钟（推荐）</option>
              <option value={5}>每 5 分钟</option>
              <option value={15}>每 15 分钟</option>
            </select>
          </div>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>拦截营销邮件隐藏追踪像素（推荐开启）</span>
            <input type="checkbox" checked={prefs.blockTrackers} onChange={(e) => onUpdatePrefs({ blockTrackers: e.target.checked })} />
          </label>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>默认屏蔽所有外部远程图片</span>
            <input type="checkbox" checked={prefs.blockRemoteImages} onChange={(e) => onUpdatePrefs({ blockRemoteImages: e.target.checked })} />
          </label>
          <label style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 13 }}>
            <span>启动 UniMail 时需要输入隐私密码解锁（默认关闭）</span>
            <input type="checkbox" checked={prefs.lockOnLaunch} onChange={(e) => onUpdatePrefs({ lockOnLaunch: e.target.checked })} />
          </label>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
            <input
              type="password"
              className="input-field"
              style={{ maxWidth: 240 }}
              placeholder="设置或清除隐私解锁 PIN（留空清除）"
              value={pinDraft}
              onChange={(e) => setPinDraft(e.target.value)}
            />
            <button
              type="button"
              className="btn"
              onClick={async () => {
                await api.setPrivacyPIN(pinDraft);
                setPinDraft('');
                onToast(pinDraft ? '已保存本地隐私密码' : '已清除隐私密码');
              }}
            >
              更新 PIN
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};

// 6. Storage & OneDrive Backup (Hot-Swappable Live Storage Directory!)
const StorageBackupTool: React.FC<{ onToast: (m: string) => void; onRefreshMail: () => void }> = ({ onToast, onRefreshMail }) => {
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
        onToast(`${successPrefix}：${dir}（已即时生效，无需重启）`);
      }
    } catch (e) {
      onToast(`迁移失败：${String(e)}`);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>邮件存储路径与本地备份</h2>
          <p>自由指定邮件数据库与加密凭据存放路径（支持 D 盘、移动硬盘或 OneDrive），切换立即生效。</p>
        </div>
        <button type="button" className="btn" onClick={() => void api.openDataFolder()}>
          <FolderOpen size={14} /> 在资源管理器打开
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card">
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>当前活跃存储目录</div>
          <div style={{ fontFamily: 'ui-monospace, Consolas, monospace', fontSize: 13, marginTop: 4, wordBreak: 'break-all', fontWeight: 600 }}>
            {st?.activeDir || '加载中…'}
          </div>
          <div style={{ display: 'flex', gap: 18, marginTop: 10, fontSize: 12.5, color: 'var(--ink-2)' }}>
            <span>账号：{st?.accountCount ?? 0}</span>
            <span>邮件：{st?.messageCount ?? 0}</span>
            <span>附件：{st?.attachmentCount ?? 0}</span>
            <span>数据库体积：{st?.databaseSizeKB ?? 0} KB</span>
          </div>

          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 14 }}>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy}
              onClick={() => void runMigrate(() => api.chooseAndMigrateStorageDir(), '已迁移邮件存储目录至')}
            >
              <FolderOpen size={13} /> 浏览选择新目录并迁移
            </button>
            <button
              type="button"
              className="btn"
              disabled={busy}
              onClick={() => void runMigrate(() => api.useOneDriveStorage(), '已迁移至 OneDrive 目录')}
            >
              <Cloud size={13} /> 迁移至 OneDrive
            </button>
            <button
              type="button"
              className="btn"
              disabled={busy}
              onClick={() => void runMigrate(() => api.resetStorageToDefault(), '已恢复默认存储目录')}
            >
              恢复默认目录
            </button>
          </div>

          <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
            <input
              className="input-field"
              placeholder="也可以直接输入目标目录路径，例如 D:\UniMailData"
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
                }, '已迁移邮件存储目录至')
              }
            >
              指定路径迁移
            </button>
          </div>
        </div>

        <div className="card">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 10 }}>
            <strong style={{ fontSize: 13.5 }}>原子快照备份与一键恢复 ({st?.backups.length ?? 0})</strong>
            <button
              type="button"
              className="btn btn-primary"
              disabled={busy}
              onClick={async () => {
                const p = await api.createBackupNow();
                reload();
                onToast(`已创建备份快照：${p}`);
              }}
            >
              <HardDrive size={13} /> 立即创建备份快照
            </button>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {!st?.backups.length ? (
              <div style={{ fontSize: 12.5, color: 'var(--ink-3)' }}>暂未创建本地快照备份</div>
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
                        onToast('已从备份快照恢复全部邮件与账号数据');
                      } catch (e) {
                        onToast(`恢复失败：${String(e)}`);
                      } finally {
                        setBusy(false);
                      }
                    }}
                  >
                    恢复此备份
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
  const [copied, setCopied] = useState(false);

  const copyCfg = () => {
    void navigator.clipboard.writeText(mcpInfo.configJson);
    setCopied(true);
    onToast('已复制 MCP JSON 配置');
    setTimeout(() => setCopied(false), 1800);
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>原生 MCP · AI Agent 接入</h2>
          <p>安装包原生内置零依赖 unimail-mcp.exe，在本地通过标准 stdio 协议向 AI 客户端安全开放 14 个邮件工具。</p>
        </div>
        <button type="button" className="btn btn-primary" onClick={copyCfg}>
          {copied ? <Check size={14} /> : <Copy size={14} />}
          <span>{copied ? '已复制 JSON' : '一键复制配置'}</span>
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card">
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 8 }}>
            <strong style={{ fontSize: 13.5, display: 'flex', alignItems: 'center', gap: 6 }}>
              <Cpu size={14} style={{ color: 'var(--accent)' }} /> Claude Desktop / Cursor / Antigravity / Codex 配置
            </strong>
            <span style={{ fontSize: 11.5, color: '#16a34a', fontWeight: 600 }}>已内置 {mcpInfo.toolCount} 个原生工具</span>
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
            可执行路径：{mcpInfo.binaryPath}
          </div>
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(240px, 1fr))', gap: 10 }}>
          {[
            ['list_accounts', '列出所有邮箱账号与未读统计'],
            ['list_messages', '按文件夹/未读/星标列出邮件'],
            ['search_messages', '跨邮箱全文搜索主题/正文/验证码'],
            ['read_message', '读取正文并自动提取验证码与金额'],
            ['sync_accounts', '实时触发 IMAP 同步'],
            ['send_email', '直接通过原生 SMTP 发送邮件'],
            ['mark_messages', '批量标已读/星标/归档/删除'],
            ['list_templates', '读取全部内置与自定义发信模板'],
            ['save_template', '创建或更新发信模板'],
            ['delete_template', '删除指定发信模板'],
            ['set_email_label', '为邮件设置或清除自定义标签'],
            ['set_email_snooze', '设置邮件待办提醒时间'],
            ['set_email_note', '添加或编辑邮件私人备注'],
            ['list_todo_emails', '汇总列出所有待办/提醒/备注邮件'],
          ].map(([name, desc]) => (
            <div key={name} className="card" style={{ padding: '10px 12px' }}>
              <code style={{ color: 'var(--accent)', fontWeight: 700, fontSize: 12 }}>{name}</code>
              <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 3 }}>{desc}</div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};

// 8. Help Center, Windows Shortcuts & Software Update Check
const HelpCenterTool: React.FC<{ onToast: (m: string) => void }> = ({ onToast }) => {
  const [checking, setChecking] = useState(false);
  const [installing, setInstalling] = useState(false);
  const [updateMsg, setUpdateMsg] = useState('已启用自动检测更新（启动时及每 6 小时自动检查官网最新版本）');
  const [pendingRelease, setPendingRelease] = useState<{ version: string; downloadUrl: string; sha256?: string; notes?: string } | null>(null);

  const checkNow = async () => {
    setChecking(true);
    try {
      const res = await api.checkForUpdates();
      setUpdateMsg(res.message);
      setPendingRelease(res.hasUpdate && res.release ? res.release : null);
      onToast(res.message);
    } catch (e) {
      const msg = `检查更新失败：${String(e)}`;
      setUpdateMsg(msg);
      onToast(msg);
    } finally {
      setChecking(false);
    }
  };

  return (
    <div className="tool-page">
      <div className="tool-header">
        <div>
          <h2>帮助中心、快捷键与软件更新</h2>
          <p>UniMail for Windows v3.5.0 (Build 28) · 纯原生 Go + Edge WebView2 架构</p>
        </div>
        <button type="button" className="btn btn-primary" disabled={checking} onClick={() => void checkNow()}>
          {checking ? '检查中…' : '立即检查更新'}
        </button>
      </div>
      <div className="tool-content" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <div className="card" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12 }}>
          <div>
            <strong style={{ fontSize: 13.5 }}>自动更新状态</strong>
            <div style={{ fontSize: 12.5, color: 'var(--ink-2)', marginTop: 3 }}>{updateMsg}</div>
            {pendingRelease?.notes && <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 2 }}>{pendingRelease.notes}</div>}
          </div>
          {pendingRelease && (
            <button
              type="button"
              className="btn btn-primary"
              disabled={installing}
              onClick={async () => {
                setInstalling(true);
                try {
                  await api.downloadAndInstallUpdate(pendingRelease.downloadUrl, pendingRelease.sha256 ?? '');
                  onToast('更新包下载并校验完成，正在启动安装向导…');
                } catch (e) {
                  onToast(`更新失败：${String(e)}`);
                } finally {
                  setInstalling(false);
                }
              }}
            >
              {installing ? '正在下载…' : `下载并安装 v${pendingRelease.version}`}
            </button>
          )}
        </div>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(300px, 1fr))', gap: 14 }}>
          <div className="card">
            <strong style={{ fontSize: 14, display: 'flex', alignItems: 'center', gap: 6, marginBottom: 10 }}>
              <HelpCircle size={15} style={{ color: 'var(--accent)' }} /> 全局快捷键
            </strong>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
              {[
                ['Ctrl + N', '撰写新邮件'],
                ['Ctrl + K', '呼出全局命令面板'],
                ['Ctrl + F', '聚焦搜索框'],
                ['Ctrl + Alt + F', '当前邮件正文内查找'],
                ['Ctrl + R', '立即同步全部邮箱'],
                ['Ctrl + E', '归档当前邮件'],
                ['Ctrl + Z', '撤销删除 / 归档'],
                ['Ctrl + Shift + R', '回复当前邮件'],
                ['Ctrl + Shift + F', '转发当前邮件'],
                ['Ctrl + Shift + O', '在独立窗口打开邮件'],
                ['↑ / ↓ / Enter / Del', '列表单键快速浏览与删除'],
              ].map(([k, d]) => (
                <div key={k} style={{ display: 'flex', justifyContent: 'space-between', borderBottom: '1px solid var(--hairline)', paddingBottom: 6 }}>
                  <code style={{ fontWeight: 600, color: 'var(--accent)' }}>{k}</code>
                  <span style={{ color: 'var(--ink-2)' }}>{d}</span>
                </div>
              ))}
            </div>
          </div>

          <div className="card">
            <strong style={{ fontSize: 14, marginBottom: 10, display: 'block' }}>隐私、后台与架构说明</strong>
            <ul style={{ paddingLeft: 18, fontSize: 13, color: 'var(--ink-2)', lineHeight: 1.8 }}>
              <li>关闭窗口默认最小化到 Windows 系统托盘，保持 IMAP IDLE 实时收信；右键托盘图标可彻底退出。</li>
              <li>零云端中转服务器：直连官方 IMAP / SMTP 与 OAuth 2.0，凭据本机 AES-256-GCM 加密。</li>
              <li>深度兼容网易 163/126 RFC 2971 IMAP ID 握手与中文 GB18030 / GBK 解码。</li>
              <li>内置零依赖 <code>unimail-mcp.exe</code>，支持所有标准 stdio MCP AI 客户端。</li>
            </ul>
          </div>
        </div>
      </div>
    </div>
  );
};
