import React, { useEffect, useState } from 'react';
import {
  Inbox, Mail, Star, Bell, Send, FileText, Archive, Trash2,
  Paperclip, Filter, Users, FileCode2, Palette, HardDrive, Cpu, HelpCircle,
  Plus, ChevronDown, ChevronRight, Folder, Settings2, RefreshCw, AlertCircle,
  FolderPlus, Pencil, CheckCheck, X, ShieldAlert, Layers,
} from 'lucide-react';
import { FolderRole, MailAccount, MailFolder, SidebarNavTarget, SyncAccountStatus } from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { useI18n } from '../i18n';
import { ContextMenu, ContextMenuItem } from './ContextMenu';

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
  syncStatusByAccount: Record<string, SyncAccountStatus>;
  autoSyncMinutes: number;
  onSelectNav: (target: SidebarNavTarget) => void;
  onAddAccount: () => void;
  onEditAccount: (acc: MailAccount) => void;
  onSyncAll: () => void;
  onSyncAccount: (accountId: string) => void;
  onCreateFolder: (accountId: string, name: string) => Promise<void>;
  onRenameFolder: (accountId: string, folder: MailFolder, newName: string) => Promise<void>;
  onDeleteFolder: (accountId: string, folder: MailFolder) => Promise<void>;
  onMarkAllRead: (view: string, accountId: string, folderId: string) => Promise<void>;
  onEmptyTrash: (accountId: string) => Promise<void>;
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

const ROLE_SORT_ORDER: Record<FolderRole, number> = {
  inbox: 0,
  drafts: 1,
  sent: 2,
  archive: 3,
  allMail: 4,
  junk: 5,
  trash: 6,
  custom: 7,
};

function renderFolderIcon(role: FolderRole): React.ReactNode {
  switch (role) {
    case 'inbox':
      return <Inbox size={12.5} color="#0071e3" style={{ flexShrink: 0 }} />;
    case 'sent':
      return <Send size={12.5} color="var(--ink-2)" style={{ flexShrink: 0 }} />;
    case 'drafts':
      return <FileText size={12.5} color="#f59e0b" style={{ flexShrink: 0 }} />;
    case 'archive':
      return <Archive size={12.5} color="#10b981" style={{ flexShrink: 0 }} />;
    case 'trash':
      return <Trash2 size={12.5} color="#e5484d" style={{ flexShrink: 0 }} />;
    case 'junk':
      return <ShieldAlert size={12.5} color="#f97316" style={{ flexShrink: 0 }} />;
    case 'allMail':
      return <Layers size={12.5} color="#8b5cf6" style={{ flexShrink: 0 }} />;
    default:
      return <Folder size={12.5} color="var(--ink-3)" style={{ flexShrink: 0 }} />;
  }
}

function folderNestingInfo(f: MailFolder, fallbackLabel: string): { leaf: string; depth: number; fullPath: string } {
  if (f.role !== 'custom') {
    return { leaf: fallbackLabel, depth: 0, fullPath: fallbackLabel };
  }
  const raw = f.displayName || fallbackLabel;
  const sep = raw.includes('/') ? '/' : (raw.includes('.') && !raw.startsWith('[') ? '.' : '');
  if (!sep) {
    return { leaf: raw, depth: 0, fullPath: raw };
  }
  const parts = raw.split(sep).map((s) => s.trim()).filter(Boolean);
  if (parts.length <= 1) {
    return { leaf: raw, depth: 0, fullPath: raw };
  }
  return {
    leaf: parts[parts.length - 1],
    depth: Math.min(3, parts.length - 1),
    fullPath: parts.join(' / '),
  };
}

export const Sidebar: React.FC<SidebarProps> = React.memo(({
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
  syncStatusByAccount,
  autoSyncMinutes,
  onSelectNav,
  onAddAccount,
  onEditAccount,
  onSyncAll,
  onSyncAccount,
  onCreateFolder,
  onRenameFolder,
  onDeleteFolder,
  onMarkAllRead,
  onEmptyTrash,
  onDropMessage,
  onExitDemo,
  onLoadDemo,
}) => {
  const { t, tr } = useI18n();
  const [expandedAccounts, setExpandedAccounts] = useState<Record<string, boolean>>({});
  const [hasAutoExpanded, setHasAutoExpanded] = useState(false);

  // Auto-expand the first account on initial launch so users can immediately see their IMAP folder tree
  useEffect(() => {
    if (!hasAutoExpanded && accounts.length > 0) {
      setExpandedAccounts((prev) => ({ ...prev, [accounts[0].id]: true }));
      setHasAutoExpanded(true);
    }
  }, [accounts, hasAutoExpanded]);

  // Also ensure the active folder's account stays expanded
  useEffect(() => {
    if (nav.kind === 'folder') {
      setExpandedAccounts((prev) => (prev[nav.accountId] ? prev : { ...prev, [nav.accountId]: true }));
    }
  }, [nav]);
  const [dropTargetKey, setDropTargetKey] = useState<string | null>(null);
  const [ctxMenu, setCtxMenu] = useState<{ x: number; y: number; items: ContextMenuItem[] } | null>(null);
  const [folderDialog, setFolderDialog] = useState<
    | { mode: 'create'; accountId: string; accountName: string }
    | { mode: 'rename'; accountId: string; folder: MailFolder }
    | null
  >(null);
  const [folderNameInput, setFolderNameInput] = useState('');
  const [folderBusy, setFolderBusy] = useState(false);

  // Close folder create/rename dialog on Escape (capturing so it doesn't leak to App global handler)
  useEffect(() => {
    if (!folderDialog) return;
    const onEsc = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        if (!folderBusy) setFolderDialog(null);
      }
    };
    window.addEventListener('keydown', onEsc, true);
    return () => window.removeEventListener('keydown', onEsc, true);
  }, [folderDialog, folderBusy]);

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

  const submitFolderDialog = async () => {
    const trimmed = folderNameInput.trim();
    if (!folderDialog || !trimmed || folderBusy) return;
    setFolderBusy(true);
    try {
      if (folderDialog.mode === 'create') {
        await onCreateFolder(folderDialog.accountId, trimmed);
        setExpandedAccounts((p) => ({ ...p, [folderDialog.accountId]: true }));
      } else {
        await onRenameFolder(folderDialog.accountId, folderDialog.folder, trimmed);
      }
      setFolderDialog(null);
      setFolderNameInput('');
    } finally {
      setFolderBusy(false);
    }
  };

  const openMailboxMenu = (
    view: 'unifiedInbox' | 'unread' | 'starred' | 'todos' | 'sent' | 'drafts' | 'archive' | 'trash',
    e: React.MouseEvent,
  ) => {
    const items: ContextMenuItem[] = [];
    if (view === 'unifiedInbox' || view === 'unread') {
      items.push(
        {
          id: 'mark-all-read',
          label: tr('全部标为已读', 'Mark All as Read', 'すべて既読にする'),
          icon: <CheckCheck size={13} />,
          onClick: () => void onMarkAllRead(view, '', ''),
        },
        {
          id: 'sync-all',
          label: tr('立即同步全部邮箱', 'Sync All Accounts', 'すべてのアカウントを同期'),
          icon: <RefreshCw size={13} />,
          onClick: onSyncAll,
        },
      );
    } else if (view === 'trash') {
      items.push({
        id: 'empty-trash',
        label: tr('清空废纸篓', 'Empty Trash', 'ゴミ箱を空にする'),
        icon: <Trash2 size={13} />,
        danger: true,
        onClick: () => void onEmptyTrash(''),
      });
    }
    if (items.length > 0) {
      e.preventDefault();
      e.stopPropagation();
      setCtxMenu({ x: e.clientX, y: e.clientY, items });
    }
  };

  const openAccountMenu = (acc: MailAccount, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    const items: ContextMenuItem[] = [
      {
        id: 'sync-acc',
        label: tr('同步此邮箱', 'Sync This Account', 'このアカウントを同期'),
        icon: <RefreshCw size={13} />,
        disabled: acc.isDemo,
        onClick: () => onSyncAccount(acc.id),
      },
      {
        id: 'new-folder',
        label: tr('新建文件夹…', 'New Folder…', '新規フォルダ…'),
        icon: <FolderPlus size={13} />,
        onClick: () => {
          setFolderNameInput('');
          setFolderDialog({ mode: 'create', accountId: acc.id, accountName: acc.displayName });
        },
      },
      {
        id: 'mark-acc-read',
        label: tr('收件箱全部已读', 'Mark Inbox Read', '受信トレイをすべて既読'),
        icon: <CheckCheck size={13} />,
        onClick: () => void onMarkAllRead('inbox', acc.id, ''),
      },
      { id: 'div-acc', divider: true },
      {
        id: 'manage-acc',
        label: tr('管理账号设置…', 'Account Settings…', 'アカウント設定…'),
        icon: <Settings2 size={13} />,
        onClick: () => onEditAccount(acc),
      },
    ];
    setCtxMenu({ x: e.clientX, y: e.clientY, items });
  };

  const openFolderMenu = (acc: MailAccount, f: MailFolder, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();
    const items: ContextMenuItem[] = [
      {
        id: 'mark-folder-read',
        label: tr('此文件夹全部已读', 'Mark Folder as Read', 'フォルダをすべて既読'),
        icon: <CheckCheck size={13} />,
        onClick: () => void onMarkAllRead('folder', acc.id, f.id),
      },
    ];
    if (f.role === 'trash') {
      items.push({
        id: 'empty-acc-trash',
        label: tr('清空此账号废纸篓', 'Empty Account Trash', 'このゴミ箱を空にする'),
        icon: <Trash2 size={13} />,
        danger: true,
        onClick: () => void onEmptyTrash(acc.id),
      });
    }
    if (f.role === 'custom') {
      items.push(
        { id: 'div-fld', divider: true },
        {
          id: 'rename-fld',
          label: tr('重命名文件夹…', 'Rename Folder…', 'フォルダ名を変更…'),
          icon: <Pencil size={13} />,
          onClick: () => {
            setFolderNameInput(f.displayName);
            setFolderDialog({ mode: 'rename', accountId: acc.id, folder: f });
          },
        },
        {
          id: 'delete-fld',
          label: tr('删除文件夹', 'Delete Folder', 'フォルダを削除'),
          icon: <Trash2 size={13} />,
          danger: true,
          onClick: () => void onDeleteFolder(acc.id, f),
        },
      );
    }
    setCtxMenu({ x: e.clientX, y: e.clientY, items });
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

  const anyAccountSyncing = syncing || Object.values(syncStatusByAccount).some((s) => s.status === 'syncing');
  const syncFooterText = anyAccountSyncing
    ? t('正在同步…')
    : autoSyncMinutes > 0
      ? tr(`已同步 · 每${autoSyncMinutes}分钟自动`, `Synced · Auto ${autoSyncMinutes}m`, `同期済 · ${autoSyncMinutes}分毎`)
      : t('手动同步');

  return (
    <aside
      className="sidebar"
      style={width ? { width, minWidth: width, maxWidth: width } : undefined}
    >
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
              onContextMenu={(e) => openMailboxMenu(mb.view, e)}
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
          const accFolders = folders
            .filter((f) => f.accountId === acc.id)
            .sort((a, b) => {
              const ra = ROLE_SORT_ORDER[a.role] ?? 7;
              const rb = ROLE_SORT_ORDER[b.role] ?? 7;
              if (ra !== rb) return ra - rb;
              return a.displayName.localeCompare(b.displayName);
            });
          const inboxUnread = accFolders.find((f) => f.role === 'inbox')?.unreadCount ?? 0;
          const colorHex = ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3';
          const badge = shortProviderBadge(acc.providerId, acc.displayName);
          const liveStatus = syncStatusByAccount[acc.id];
          const isAccSyncing = liveStatus?.status === 'syncing';
          const errText = liveStatus?.status === 'error' ? liveStatus.error : acc.lastError;

          return (
            <div key={acc.id}>
              <div
                className="sidebar-item"
                style={{ cursor: 'pointer' }}
                onClick={() => setExpandedAccounts((p) => ({ ...p, [acc.id]: !p[acc.id] }))}
                onContextMenu={(e) => openAccountMenu(acc, e)}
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
                  {isAccSyncing && <RefreshCw size={11} className="spin" style={{ color: 'var(--accent)' }} />}
                  {!isAccSyncing && errText && (
                    <button
                      type="button"
                      className="btn-icon"
                      style={{ width: 20, height: 20, color: '#e5484d' }}
                      title={tr(`同步失败：${errText}（点击重试）`, `Sync failed: ${errText} (Click to retry)`, `同期失敗：${errText}（クリックで再試行）`)}
                      onClick={(e) => {
                        e.stopPropagation();
                        onSyncAccount(acc.id);
                      }}
                    >
                      <AlertCircle size={12} />
                    </button>
                  )}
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
                <div style={{ paddingLeft: 18 }}>
                  {accFolders.map((f) => {
                    const lbl = folderDisplayName(f);
                    const nest = folderNestingInfo(f, lbl);
                    const fTarget: SidebarNavTarget = { kind: 'folder', accountId: acc.id, folderId: f.id, title: `${acc.displayName} · ${nest.fullPath}` };
                    const dropKey = `fld-${f.id}`;
                    return (
                      <button
                        key={f.id}
                        type="button"
                        className={`sidebar-item ${isNavActive(fTarget) ? 'active' : ''} ${dropTargetKey === dropKey ? 'drop-over' : ''}`}
                        style={{ padding: `4px 8px 4px ${8 + nest.depth * 12}px`, fontSize: 12 }}
                        title={nest.fullPath}
                        onClick={() => onSelectNav(fTarget)}
                        onContextMenu={(e) => openFolderMenu(acc, f, e)}
                        onDragOver={(e) => handleDragOver(dropKey, e)}
                        onDragLeave={() => dropTargetKey === dropKey && setDropTargetKey(null)}
                        onDrop={(e) => handleDrop({ kind: 'folder', folderId: f.id, role: f.role }, e)}
                      >
                        <span className="sidebar-item-left">
                          {renderFolderIcon(f.role)}
                          <span>{nest.leaf}</span>
                        </span>
                        {f.unreadCount > 0 && <span className="badge-count">{f.unreadCount}</span>}
                      </button>
                    );
                  })}
                  <button
                    type="button"
                    className="sidebar-item"
                    style={{ padding: '3px 8px', fontSize: 11.2, color: 'var(--ink-3)' }}
                    onClick={() => {
                      setFolderNameInput('');
                      setFolderDialog({ mode: 'create', accountId: acc.id, accountName: acc.displayName });
                    }}
                  >
                    <span className="sidebar-item-left" style={{ gap: 6 }}>
                      <FolderPlus size={11} />
                      <span>{tr('新建文件夹', 'New Folder', '新規フォルダ')}</span>
                    </span>
                  </button>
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
          style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--ink-2)', display: 'flex', alignItems: 'center', gap: 5, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}
          onClick={onSyncAll}
          disabled={anyAccountSyncing}
          title={t('点击立即同步全部邮箱')}
        >
          <span
            style={{
              width: 6,
              height: 6,
              borderRadius: '50%',
              background: anyAccountSyncing ? 'var(--accent)' : '#22c55e',
              flexShrink: 0,
            }}
          />
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis' }}>{syncFooterText}</span>
        </button>

        {hasDemo ? (
          <button
            type="button"
            style={{ border: 'none', background: 'transparent', fontSize: 11, color: '#d97706', fontWeight: 600, flexShrink: 0 }}
            onClick={onExitDemo}
          >
            {t('退出演示')}
          </button>
        ) : accounts.length === 0 ? (
          <button
            type="button"
            style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--accent)', fontWeight: 600, flexShrink: 0 }}
            onClick={onLoadDemo}
          >
            {t('载入演示')}
          </button>
        ) : null}
      </div>

      {ctxMenu && <ContextMenu x={ctxMenu.x} y={ctxMenu.y} items={ctxMenu.items} onClose={() => setCtxMenu(null)} />}

      {/* Native-Style Folder Create / Rename Dialog */}
      {folderDialog && (
        <div className="modal-backdrop" onClick={() => !folderBusy && setFolderDialog(null)}>
          <div className="modal-window" style={{ width: 'min(380px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)', height: 42 }}>
              <strong style={{ fontSize: 13.5 }}>
                {folderDialog.mode === 'create'
                  ? tr(`新建文件夹 · ${folderDialog.accountName}`, `New Folder · ${folderDialog.accountName}`, `新規フォルダ · ${folderDialog.accountName}`)
                  : tr('重命名文件夹', 'Rename Folder', 'フォルダ名を変更')}
              </strong>
              <button type="button" className="btn-icon" onClick={() => setFolderDialog(null)} disabled={folderBusy}>
                <X size={15} />
              </button>
            </div>
            <div style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 12 }}>
              <input
                autoFocus
                className="input-field"
                placeholder={tr('输入文件夹名称（支持中文）', 'Enter folder name', 'フォルダ名を入力')}
                value={folderNameInput}
                onChange={(e) => setFolderNameInput(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') void submitFolderDialog();
                  if (e.key === 'Escape') {
                    e.preventDefault();
                    e.stopPropagation();
                    if (!folderBusy) setFolderDialog(null);
                  }
                }}
              />
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
                <button type="button" className="btn" onClick={() => setFolderDialog(null)} disabled={folderBusy}>
                  {t('取消')}
                </button>
                <button
                  type="button"
                  className="btn btn-primary"
                  disabled={!folderNameInput.trim() || folderBusy}
                  onClick={() => void submitFolderDialog()}
                >
                  {folderBusy ? tr('保存中…', 'Saving…', '保存中…') : t('保存')}
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </aside>
  );
});
