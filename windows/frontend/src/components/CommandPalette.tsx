import React, { useMemo, useState } from 'react';
import { Search, PenSquare, RefreshCw, Palette, Cpu, Inbox, Star, Paperclip, Globe, Keyboard } from 'lucide-react';
import { AppLanguagePref, MailMessage, SidebarNavTarget, VisualVibeId } from '../types/mail';
import { CURATED_THEMES, getThemeText } from '../themes/themes';
import { useI18n } from '../i18n';

interface CommandPaletteProps {
  messages: MailMessage[];
  onClose: () => void;
  onCompose: () => void;
  onSyncAll: () => void;
  onSelectNav: (nav: SidebarNavTarget) => void;
  onSelectMessage: (msg: MailMessage) => void;
  onSwitchTheme: (id: VisualVibeId) => void;
  onSwitchLanguage: (lang: AppLanguagePref) => void;
  onShowShortcuts: () => void;
}

export const CommandPalette: React.FC<CommandPaletteProps> = ({
  messages,
  onClose,
  onCompose,
  onSyncAll,
  onSelectNav,
  onSelectMessage,
  onSwitchTheme,
  onSwitchLanguage,
  onShowShortcuts,
}) => {
  const { t, tr, lang } = useI18n();
  const [query, setQuery] = useState('');

  const items = useMemo(() => {
    const q = query.trim().toLowerCase();
    const actions: Array<{ id: string; label: string; group: string; icon: React.ReactNode; run: () => void }> = [
      { id: 'act-compose', label: t('撰写新邮件 (Ctrl+N)'), group: t('快捷操作'), icon: <PenSquare size={14} />, run: onCompose },
      { id: 'act-sync', label: t('立即同步全部邮箱 (Ctrl+R)'), group: t('快捷操作'), icon: <RefreshCw size={14} />, run: onSyncAll },
      { id: 'act-shortcuts', label: t('键盘快捷键 (?)'), group: t('快捷操作'), icon: <Keyboard size={14} />, run: onShowShortcuts },
      { id: 'nav-inbox', label: t('前往：统一收件箱'), group: t('视图跳转'), icon: <Inbox size={14} />, run: () => onSelectNav({ kind: 'mailbox', view: 'unifiedInbox' }) },
      { id: 'nav-star', label: t('前往：星标邮件'), group: t('视图跳转'), icon: <Star size={14} />, run: () => onSelectNav({ kind: 'mailbox', view: 'starred' }) },
      { id: 'nav-att', label: t('打开：附件中心'), group: t('效率工具'), icon: <Paperclip size={14} />, run: () => onSelectNav({ kind: 'tool', tool: 'attachments' }) },
      { id: 'nav-mcp', label: t('打开：MCP · AI Agent 配置'), group: t('效率工具'), icon: <Cpu size={14} />, run: () => onSelectNav({ kind: 'tool', tool: 'mcp' }) },
      { id: 'lang-system', label: tr('语言：跟随系统', 'Language: Follow System', '言語：システムに従う'), group: t('界面语言'), icon: <Globe size={14} />, run: () => onSwitchLanguage('system') },
      { id: 'lang-zh', label: tr('语言：简体中文', 'Language: 简体中文 (Chinese)', '言語：简体中文（中国語）'), group: t('界面语言'), icon: <Globe size={14} />, run: () => onSwitchLanguage('zh-Hans') },
      { id: 'lang-en', label: tr('语言：English', 'Language: English', '言語：English（英語）'), group: t('界面语言'), icon: <Globe size={14} />, run: () => onSwitchLanguage('en') },
      { id: 'lang-ja', label: tr('语言：日本語', 'Language: 日本語 (Japanese)', '言語：日本語'), group: t('界面语言'), icon: <Globe size={14} />, run: () => onSwitchLanguage('ja') },
      ...CURATED_THEMES.map((th) => {
        const txt = getThemeText(th, lang);
        return {
          id: `theme-${th.id}`,
          label: tr(`切换主题：${txt.name}（${txt.subtitle}）`, `Theme: ${txt.name} (${txt.subtitle})`, `テーマ：${txt.name}（${txt.subtitle}）`),
          group: t('主题外观'),
          icon: <Palette size={14} />,
          run: () => onSwitchTheme(th.id),
        };
      }),
      ...messages.slice(0, 30).map((m) => ({
        id: `msg-${m.id}`,
        label: `${m.subject} — ${m.from.name || m.from.address}`,
        group: t('匹配邮件'),
        icon: <Inbox size={14} />,
        run: () => onSelectMessage(m),
      })),
    ];
    if (!q) return actions.slice(0, 14);
    return actions.filter((a) => a.label.toLowerCase().includes(q) || a.group.toLowerCase().includes(q)).slice(0, 14);
  }, [query, messages, lang, t, tr, onCompose, onSyncAll, onShowShortcuts, onSelectNav, onSelectMessage, onSwitchTheme, onSwitchLanguage]);

  return (
    <div className="modal-backdrop" onClick={onClose} style={{ alignItems: 'flex-start', paddingTop: '12vh' }}>
      <div className="modal-window" style={{ width: 'min(560px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '12px 16px', borderBottom: '1px solid var(--hairline)' }}>
          <Search size={16} style={{ color: 'var(--ink-3)' }} />
          <input
            autoFocus
            type="text"
            placeholder={t('输入命令、主题名、文件夹或搜索邮件… (Esc 关闭)')}
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Escape') onClose();
              if (e.key === 'Enter' && items[0]) {
                items[0].run();
                onClose();
              }
            }}
            style={{ border: 'none', outline: 'none', background: 'transparent', color: 'var(--ink)', fontSize: 14.5, flex: 1 }}
          />
        </div>
        <div style={{ maxHeight: 380, overflowY: 'auto', padding: 8 }}>
          {items.map((it) => (
            <button
              key={it.id}
              type="button"
              className="sidebar-item"
              style={{ padding: '8px 10px' }}
              onClick={() => {
                it.run();
                onClose();
              }}
            >
              <span className="sidebar-item-left">
                {it.icon}
                <span>{it.label}</span>
              </span>
              <span style={{ fontSize: 11, color: 'var(--ink-3)', flexShrink: 0 }}>{it.group}</span>
            </button>
          ))}
        </div>
      </div>
    </div>
  );
};
