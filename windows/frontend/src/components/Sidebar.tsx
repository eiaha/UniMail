import React, { useState } from 'react';
import {
  Inbox, Mail, Star, Bell, Send, FileText, Archive, Trash2,
  Paperclip, Filter, Users, FileCode2, Palette, HardDrive, Cpu, HelpCircle,
  Plus, ChevronDown, ChevronRight, Folder, Settings2,
} from 'lucide-react';
import { FolderRole, MailAccount, MailFolder, SidebarNavTarget } from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { useI18n } from '../i18n';

interface SidebarProps {
  width?: number;
  accounts: MailAccount[];
  folders: MailFolder[];
  nav: SidebarNavTarget;
  unreadInboxCount: number;
  starredCount: number;
  todoCount: number;
  attachmentCount: number;
  templateCount: number;
  syncing: boolean;
  autoSyncMinutes: number;
  onSelectNav: (target: SidebarNavTarget) => void;
  onAddAccount: () => void;
  onEditAccount: (acc: MailAccount) => void;
  onSyncAll: () => void;
  onDropMessage: (
    messageId: string,
    action: { kind: 'star' | 'archive' | 'trash' } | { kind: 'folder'; folderId: string; role: string },
  ) => void;
  onExitDemo: () => void;
  onLoadDemo: () => void;
}

function shortProviderBadge(providerId: string, name: string): string {
  switch (providerId) {
    case 'qq': return 'QQ';
    case 'netease-163': return '163';
    case 'netease-126': return '126';
    case 'aliyun-enterprise': return 'Ali';
    case 'tencent-exmail': return 'Ex';
    case 'icloud': return 'iC';
    case 'gmail': return 'G';
    case 'outlook': return 'OL';
    case 'feishu': return 'FS';
    default: return name.slice(0, 2);
  }
}

export const Sidebar: React.FC<SidebarProps> = ({
  width,
  accounts,
  folders,
  nav,
  unreadInboxCount,
  starredCount,
  todoCount,
  attachmentCount,
  templateCount,
  syncing,
  autoSyncMinutes,
  onSelectNav,
  onAddAccount,
  onEditAccount,
  onSyncAll,
  onDropMessage,
  onExitDemo,
  onLoadDemo,
}) => {
  const { t, tr } = useI18n();
  const [expandedAccounts, setExpandedAccounts] = useState<Record<string, boolean>>({});
  const [dropTargetKey, setDropTargetKey] = useState<string | null>(null);
  const hasDemo = accounts.some((a) => a.isDemo);

  const folderDisplayName = (f: MailFolder): string => {
    const roleLabel: Partial<Record<FolderRole, string>> = {
      inbox: t('收件箱'),
      sent: t('已发送'),
      drafts: t('草稿箱'),
      trash: t('废纸篓'),
      junk: t('垃圾邮件'),
      archive: t('归档'),
      allMail: t('全部邮件'),
    };
    return roleLabel[f.role] ?? f.displayName;
  };

  const isNavActive = (tTarget: SidebarNavTarget): boolean => {
    if (nav.kind !== tTarget.kind) return false;
    if (nav.kind === 'mailbox' && tTarget.kind === 'mailbox') return nav.view === tTarget.view;
    if (nav.kind === 'folder' && tTarget.kind === 'folder') return nav.folderId === tTarget.folderId;
    if (nav.kind === 'tool' && tTarget.kind === 'tool') return nav.tool === tTarget.tool;
    return false;
  };

  const handleDragOver = (key: string, e: React.DragEvent) => {
    e.preventDefault();
    e.dataTransfer.dropEffect = 'move';
    if (dropTargetKey !== key) setDropTargetKey(key);
  };

  const handleDrop = (
    action: { kind: 'star' | 'archive' | 'trash' } | { kind: 'folder'; folderId: string; role: string },
    e: React.DragEvent,
  ) => {
    e.preventDefault();
    setDropTargetKey(null);
    const msgId = e.dataTransfer.getData('text/unimail-message-id');
    if (msgId) onDropMessage(msgId, action);
  };

  const mailboxes: Array<{
    view: 'unifiedInbox' | 'unread' | 'starred' | 'todos' | 'sent' | 'drafts' | 'archive' | 'trash';
    label: string;
    icon: React.ReactNode;
    count?: number;
    dropAction?: { kind: 'star' | 'archive' | 'trash' };
  }> = [
    { view: 'unifiedInbox', label: t('统一收件箱'), icon: <Inbox size={15} color="#0071e3" />, count: unreadInboxCount },
    { view: 'unread', label: t('未读邮件'), icon: <Mail size={15} color="#3b82f6" />, count: unreadInboxCount },
    { view: 'starred', label: t('星标邮件'), icon: <Star size={15} color="#f59e0b" />, count: starredCount, dropAction: { kind: 'star' } },
    { view: 'todos', label: t('待办提醒'), icon: <Bell size={15} color="#f97316" />, count: todoCount },
    { view: 'sent', label: t('已发送'), icon: <Send size={14} color="var(--ink-2)" /> },
    { view: 'drafts', label: t('草稿箱'), icon: <FileText size={14} color="var(--ink-2)" /> },
    { view: 'archive', label: t('归档'), icon: <Archive size={14} color="var(--ink-2)" />, dropAction: { kind: 'archive' } },
    { view: 'trash', label: t('废纸篓'), icon: <Trash2 size={14} color="var(--ink-2)" />, dropAction: { kind: 'trash' } },
  ];

  const tools: Array<{
    tool: 'attachments' | 'rules' | 'contacts' | 'templates' | 'themes' | 'storage' | 'mcp' | 'help';
    label: string;
    icon: React.ReactNode;
    count?: number;
  }> = [
    { tool: 'attachments', label: t('附件中心'), icon: <Paperclip size={14} color="#14b8a6" />, count: attachmentCount },
    { tool: 'rules', label: t('自动规则'), icon: <Filter size={14} color="#6366f1" /> },
    { tool: 'contacts', label: t('通讯录'), icon: <Users size={14} color="#22c55e" /> },
    { tool: 'templates', label: t('发送模板'), icon: <FileCode2 size={14} color="#f59e0b" />, count: templateCount },
    { tool: 'themes', label: t('主题外观'), icon: <Palette size={14} color="#ec4899" /> },
    { tool: 'storage', label: t('存储与备份'), icon: <HardDrive size={14} color="#0ea5e9" /> },
    { tool: 'mcp', label: t('MCP · AI Agent'), icon: <Cpu size={14} color="#a855f7" /> },
    { tool: 'help', label: t('帮助与快捷键'), icon: <HelpCircle size={14} color="var(--ink-2)" /> },
  ];

  const syncFooterText = syncing
    ? t('正在同步…')
    : autoSyncMinutes > 0
      ? tr(`刚刚同步 · 每${autoSyncMinutes}分钟自动`, `Synced · Auto ${autoSyncMinutes}m`, `同期済 · ${autoSyncMinutes}分毎`)
      : t('手动同步');

  return (
    <aside className="sidebar" style={width ? { width } : undefined}>
      <div className="sidebar-scroll">
        <div className="sidebar-section-label">{t('统一收件')}</div>
        {mailboxes.map((mb) => {
          const target: SidebarNavTarget = { kind: 'mailbox', view: mb.view };
          const dropKey = `mb-${mb.view}`;
          return (
            <button
              key={mb.view}
              type="button"
              className={`sidebar-item ${isNavActive(target) ? 'active' : ''} ${dropTargetKey === dropKey ? 'drop-over' : ''}`}
              onClick={() => onSelectNav(target)}
              onDragOver={mb.dropAction ? (e) => handleDragOver(dropKey, e) : undefined}
              onDragLeave={() => dropTargetKey === dropKey && setDropTargetKey(null)}
              onDrop={mb.dropAction ? (e) => handleDrop(mb.dropAction!, e) : undefined}
            >
              <span className="sidebar-item-left">
                {mb.icon}
                <span>{mb.label}</span>
              </span>
              {mb.count ? <span className="badge-count">{mb.count}</span> : null}
            </button>
          );
        })}

        <div className="sidebar-section-label" style={{ marginTop: 6 }}>
          <span>{tr(`邮箱账号 (${accounts.length})`, `ACCOUNTS (${accounts.length})`, `アカウント (${accounts.length})`)}</span>
          <button type="button" className="btn-icon" style={{ width: 20, height: 20 }} onClick={onAddAccount} title={t('添加邮箱账号')}>
            <Plus size={13} />
          </button>
        </div>

        {accounts.map((acc) => {
          const expanded = !!expandedAccounts[acc.id];
          const accFolders = folders.filter((f) => f.accountId === acc.id);
          const inboxUnread = accFolders.find((f) => f.role === 'inbox')?.unreadCount ?? 0;
          const colorHex = ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3';
          const badge = shortProviderBadge(acc.providerId, acc.displayName);
          return (
            <div key={acc.id}>
              <div
                className="sidebar-item"
                style={{ cursor: 'pointer' }}
                onClick={() => setExpandedAccounts((p) => ({ ...p, [acc.id]: !p[acc.id] }))}
              >
                <span className="sidebar-item-left">
                  {expanded ? <ChevronDown size={12} color="var(--ink-3)" /> : <ChevronRight size={12} color="var(--ink-3)" />}
                  <span
                    style={{
                      width: 22,
                      height: 22,
                      borderRadius: 6,
                      background: `${colorHex}1e`,
                      color: colorHex,
                      border: `1px solid ${colorHex}45`,
                      fontSize: 9.5,
                      fontWeight: 700,
                      display: 'inline-flex',
                      alignItems: 'center',
                      justifyContent: 'center',
                      flexShrink: 0,
                    }}
                  >
                    {badge}
                  </span>
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <div style={{ fontSize: 12.2, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {acc.displayName}
                      {acc.isDemo && <span style={{ fontSize: 9.5, color: '#f59e0b', marginLeft: 4 }}>{t('演示')}</span>}
                    </div>
                    <div style={{ fontSize: 10.5, color: 'var(--ink-3)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {acc.emailAddress}
                    </div>
                  </div>
                </span>
                <div style={{ display: 'flex', alignItems: 'center', gap: 2 }}>
                  <button
                    type="button"
                    className="btn-icon"
                    style={{ width: 20, height: 20, opacity: 0.65 }}
                    title={t('管理账号（签名/颜色/删除）')}
                    onClick={(e) => {
                      e.stopPropagation();
                      onEditAccount(acc);
                    }}
                  >
                    <Settings2 size={11} />
                  </button>
                  {inboxUnread > 0 && <span className="badge-count">{inboxUnread}</span>}
                </div>
              </div>

              {expanded && (
                <div style={{ paddingLeft: 20 }}>
                  {accFolders.map((f) => {
                    const lbl = folderDisplayName(f);
                    const fTarget: SidebarNavTarget = { kind: 'folder', accountId: acc.id, folderId: f.id, title: `${acc.displayName} · ${lbl}` };
                    const dropKey = `fld-${f.id}`;
                    return (
                      <button
                        key={f.id}
                        type="button"
                        className={`sidebar-item ${isNavActive(fTarget) ? 'active' : ''} ${dropTargetKey === dropKey ? 'drop-over' : ''}`}
                        style={{ padding: '4px 8px', fontSize: 12 }}
                        onClick={() => onSelectNav(fTarget)}
                        onDragOver={(e) => handleDragOver(dropKey, e)}
                        onDragLeave={() => dropTargetKey === dropKey && setDropTargetKey(null)}
                        onDrop={(e) => handleDrop({ kind: 'folder', folderId: f.id, role: f.role }, e)}
                      >
                        <span className="sidebar-item-left">
                          <Folder size={12} color="var(--ink-3)" />
                          <span>{lbl}</span>
                        </span>
                        {f.unreadCount > 0 && <span className="badge-count">{f.unreadCount}</span>}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          );
        })}

        <div className="sidebar-section-label" style={{ marginTop: 6 }}>{t('效率工具')}</div>
        {tools.map((tl) => {
          const target: SidebarNavTarget = { kind: 'tool', tool: tl.tool };
          return (
            <button
              key={tl.tool}
              type="button"
              className={`sidebar-item ${isNavActive(target) ? 'active' : ''}`}
              onClick={() => onSelectNav(target)}
            >
              <span className="sidebar-item-left">
                {tl.icon}
                <span>{tl.label}</span>
              </span>
              {tl.count ? <span className="badge-count">{tl.count}</span> : null}
            </button>
          );
        })}
      </div>

      <div className="sidebar-footer">
        <button
          type="button"
          style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--ink-2)', display: 'flex', alignItems: 'center', gap: 4, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}
          onClick={onSyncAll}
          disabled={syncing}
        >
          <span>{syncFooterText}</span>
        </button>
        {hasDemo ? (
          <button
            type="button"
            style={{ border: 'none', background: 'transparent', fontSize: 11, color: '#d97706', fontWeight: 600, flexShrink: 0 }}
            onClick={onExitDemo}
          >
            {t('退出演示')}
          </button>
        ) : (
          <button
            type="button"
            style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--ink-3)', flexShrink: 0 }}
            onClick={onLoadDemo}
          >
            {t('加载演示')}
          </button>
        )}
      </div>
    </aside>
  );
};
