import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  PenSquare, RefreshCw, Command, Plus, Lock, Undo2, Sun, Moon,
  PanelLeft, SlidersHorizontal, Trash2, X, ArrowDownCircle,
} from 'lucide-react';
import {
  AccountColor, AppPreferences, BootstrapPayload, ComposeDraftInit, MailAccount, MailMessage,
  MailTemplate, MessageDetailResult, SidebarNavTarget, UpdateCheckResult, VisualVibeId,
} from './types/mail';
import { api } from './services/bridge';
import { ACCOUNT_COLOR_HEX, applyThemeVariables, resolveDarkMode } from './themes/themes';
import { Sidebar } from './components/Sidebar';
import { MessageList } from './components/MessageList';
import { MessageDetail } from './components/MessageDetail';
import { ComposeModal } from './components/ComposeModal';
import { AddAccountModal } from './components/AddAccountModal';
import { CommandPalette } from './components/CommandPalette';
import { StandaloneReaderModal } from './components/StandaloneReaderModal';
import { WorkspaceTools } from './components/tools/WorkspaceTools';

export const App: React.FC = () => {
  const [boot, setBoot] = useState<BootstrapPayload | null>(null);
  const [nav, setNav] = useState<SidebarNavTarget>({ kind: 'mailbox', view: 'unifiedInbox' });
  const [messages, setMessages] = useState<MailMessage[]>([]);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [detail, setDetail] = useState<MessageDetailResult | null>(null);
  const [searchText, setSearchText] = useState('');
  const [filter, setFilter] = useState<'all' | 'unread' | 'starred' | 'attachments'>('all');
  const [accountFilterId, setAccountFilterId] = useState('');
  const [focusMode, setFocusMode] = useState(false);
  const [sidebarHidden, setSidebarHidden] = useState(false);
  const [syncing, setSyncing] = useState(false);

  const [templates, setTemplates] = useState<MailTemplate[]>([]);
  const [attachmentCount, setAttachmentCount] = useState(0);
  const [composeInit, setComposeInit] = useState<ComposeDraftInit | null>(null);
  const [showAddAccount, setShowAddAccount] = useState(false);
  const [editingAccount, setEditingAccount] = useState<MailAccount | null>(null);
  const [editName, setEditName] = useState('');
  const [editColor, setEditColor] = useState<AccountColor>('blue');
  const [editSig, setEditSig] = useState('');

  const [showPalette, setShowPalette] = useState(false);
  const [standaloneId, setStandaloneId] = useState<string | null>(null);

  const [locked, setLocked] = useState(false);
  const [pinInput, setPinInput] = useState('');
  const [pinError, setPinError] = useState(false);

  const [toast, setToast] = useState<{ text: string; canUndo?: boolean } | null>(null);
  const [updateResult, setUpdateResult] = useState<UpdateCheckResult | null>(null);
  const [downloadingUpdate, setDownloadingUpdate] = useState(false);
  const toastTimer = useRef<number | null>(null);
  const markReadTimer = useRef<number | null>(null);

  const showToast = useCallback((text: string, canUndo = false) => {
    setToast({ text, canUndo });
    if (toastTimer.current) window.clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToast(null), 3200);
  }, []);

  const refreshBootstrap = useCallback(async () => {
    try {
      const data = await api.getBootstrap();
      setBoot(data);
      applyThemeVariables(data.preferences.visualVibe, data.preferences.appearance);
      void api.getTemplates().then(setTemplates).catch(() => {});
      void api.getAttachmentCatalog().then((l) => setAttachmentCount(l.length)).catch(() => {});
      return data;
    } catch (e) {
      console.error('Bootstrap failed:', e);
      return null;
    }
  }, []);

  const refreshMessages = useCallback(
    async (currentNav = nav, currentSearch = searchText, currentFilter = filter, currentAcc = accountFilterId) => {
      if (currentNav.kind === 'tool') return;
      try {
        const list = await api.queryMessages({
          view: currentNav.kind === 'folder' ? 'folder' : currentNav.view,
          accountId: currentNav.kind === 'folder' ? currentNav.accountId : currentAcc,
          folderId: currentNav.kind === 'folder' ? currentNav.folderId : '',
          searchText: currentSearch,
          filter: currentFilter,
        });
        setMessages(list);
        if (list.length > 0 && (!selectedId || !list.some((m) => m.id === selectedId))) {
          setSelectedId(list[0].id);
        } else if (list.length === 0) {
          setSelectedId(null);
          setDetail(null);
        }
      } catch (e) {
        console.error('Query messages failed:', e);
      }
    },
    [nav, searchText, filter, accountFilterId, selectedId],
  );

  useEffect(() => {
    void refreshBootstrap().then((data) => {
      if (data?.preferences.lockOnLaunch && data.preferences.privacyPinHash) {
        setLocked(true);
      }
    });
  }, [refreshBootstrap]);

  useEffect(() => {
    const unsub1 = window.runtime?.EventsOn?.('mail:synced', () => {
      void refreshBootstrap();
      void refreshMessages();
    });
    const unsub2 = window.runtime?.EventsOn?.('app:update-available', (payload: unknown) => {
      const res = payload as UpdateCheckResult;
      if (res?.hasUpdate) setUpdateResult(res);
    });
    return () => {
      if (typeof unsub1 === 'function') unsub1();
      if (typeof unsub2 === 'function') unsub2();
    };
  }, [refreshBootstrap, refreshMessages]);

  useEffect(() => {
    if (boot) void refreshMessages();
  }, [boot !== null, nav, searchText, filter, accountFilterId]);

  useEffect(() => {
    if (markReadTimer.current) {
      window.clearTimeout(markReadTimer.current);
      markReadTimer.current = null;
    }
    if (!selectedId) {
      setDetail(null);
      return;
    }
    let active = true;
    void api.getMessageDetail(selectedId).then((res) => {
      if (!active) return;
      setDetail(res);
      if (res && !res.message.isRead && boot) {
        const delay = boot.preferences.autoMarkReadDelay;
        if (delay >= 0) {
          markReadTimer.current = window.setTimeout(async () => {
            await api.toggleRead(res.message.id, true);
            setMessages((prev) => prev.map((m) => (m.id === res.message.id ? { ...m, isRead: true } : m)));
            setDetail((d) => (d && d.message.id === res.message.id ? { ...d, message: { ...d.message, isRead: true } } : d));
            void refreshBootstrap();
          }, delay * 1000);
        }
      }
    });
    return () => {
      active = false;
    };
  }, [selectedId]);

  const updatePrefs = async (patch: Partial<AppPreferences>) => {
    if (!boot) return;
    const next: AppPreferences = { ...boot.preferences, ...patch };
    setBoot({ ...boot, preferences: next });
    applyThemeVariables(next.visualVibe, next.appearance);
    await api.savePreferences(next);
  };

  const handleSyncAll = useCallback(async () => {
    if (syncing) return;
    setSyncing(true);
    try {
      const n = await api.syncAllAccounts();
      await refreshBootstrap();
      await refreshMessages();
      showToast(n > 0 ? `同步完成，收到 ${n} 封新邮件` : '全部邮箱已是最新状态');
    } catch (e) {
      showToast(`同步遇到问题：${String(e)}`);
    } finally {
      setSyncing(false);
    }
  }, [syncing, refreshBootstrap, refreshMessages, showToast]);

  const openComposeNew = useCallback(
    (opts?: { to?: string; subject?: string; body?: string }) => {
      const defaultAcc = accountFilterId || boot?.accounts[0]?.id || '';
      const acc = boot?.accounts.find((a) => a.id === defaultAcc);
      const sigSuffix = acc?.signature ? `\n\n--\n${acc.signature}` : '';
      setComposeInit({
        mode: 'new',
        accountId: defaultAcc,
        to: opts?.to ? [{ name: '', address: opts.to }] : [],
        cc: [],
        subject: opts?.subject ?? '',
        bodyText: (opts?.body ?? '') + sigSuffix,
      });
    },
    [accountFilterId, boot],
  );

  const openReply = useCallback(
    async (msg: MailMessage, replyAll: boolean) => {
      const q = await api.buildQuotedReply(msg.id, 'reply');
      const acc = boot?.accounts.find((a) => a.id === msg.accountId);
      const subj = /^re:/i.test(msg.subject) ? msg.subject : `Re: ${msg.subject}`;
      const ccList = replyAll
        ? [...msg.to, ...msg.cc].filter(
            (a) => a.address.toLowerCase() !== acc?.emailAddress.toLowerCase() && a.address.toLowerCase() !== msg.from.address.toLowerCase(),
          )
        : [];
      const sigSuffix = acc?.signature ? `\n\n--\n${acc.signature}` : '';
      setComposeInit({
        mode: replyAll ? 'replyAll' : 'reply',
        accountId: msg.accountId,
        to: [msg.from],
        cc: ccList,
        subject: subj,
        bodyText: sigSuffix,
        quotedHtml: q.quotedHtml,
        quotedPlain: q.quotedPlain,
        inReplyTo: msg.messageIdHeader,
        references: [msg.references, msg.messageIdHeader].filter(Boolean).join(' '),
        inlineAttachments: q.inlineAttachments,
      });
    },
    [boot],
  );

  const openForward = useCallback(
    async (msg: MailMessage) => {
      const q = await api.buildQuotedReply(msg.id, 'forward');
      const acc = boot?.accounts.find((a) => a.id === msg.accountId);
      const subj = /^fw[d]?:/i.test(msg.subject) ? msg.subject : `Fwd: ${msg.subject}`;
      const sigSuffix = acc?.signature ? `\n\n--\n${acc.signature}` : '';
      setComposeInit({
        mode: 'forward',
        accountId: msg.accountId,
        to: [],
        cc: [],
        subject: subj,
        bodyText: sigSuffix,
        quotedHtml: q.quotedHtml,
        quotedPlain: q.quotedPlain,
        attachments: q.fileAttachments,
        inlineAttachments: q.inlineAttachments,
      });
    },
    [boot],
  );

  const handleToggleRead = async (msg: MailMessage) => {
    const next = !msg.isRead;
    await api.toggleRead(msg.id, next);
    setMessages((prev) => prev.map((m) => (m.id === msg.id ? { ...m, isRead: next } : m)));
    if (detail?.message.id === msg.id) {
      setDetail({ ...detail, message: { ...detail.message, isRead: next } });
    }
    void refreshBootstrap();
  };

  const handleToggleStar = async (msg: MailMessage) => {
    const next = !msg.isStarred;
    await api.toggleStar(msg.id, next);
    setMessages((prev) => prev.map((m) => (m.id === msg.id ? { ...m, isStarred: next } : m)));
    if (detail?.message.id === msg.id) {
      setDetail({ ...detail, message: { ...detail.message, isStarred: next } });
    }
  };

  const handleArchive = async (msg: MailMessage) => {
    await api.archiveMessage(msg.id);
    await refreshMessages();
    await refreshBootstrap();
    showToast(`已归档「${msg.subject}」`, true);
  };

  const handleDelete = async (msg: MailMessage) => {
    await api.deleteMessage(msg.id);
    await refreshMessages();
    await refreshBootstrap();
    showToast(msg.folderRole === 'trash' ? '已永久删除邮件' : `已移入废纸篓「${msg.subject}」`, msg.folderRole !== 'trash');
  };

  const handleBatchAction = async (ids: string[], action: 'read' | 'star' | 'archive' | 'delete') => {
    const n = await api.batchAction(ids, action);
    await refreshMessages();
    await refreshBootstrap();
    showToast(`已批量处理 ${n} 封邮件`, action === 'archive' || action === 'delete');
  };

  const handleUndo = useCallback(async () => {
    const label = await api.undoLastAction();
    if (label) {
      await refreshMessages();
      await refreshBootstrap();
      showToast(label);
    }
  }, [refreshMessages, refreshBootstrap, showToast]);

  const handleDropMessage = async (
    messageId: string,
    action: { kind: 'star' | 'archive' | 'trash' } | { kind: 'folder'; folderId: string; role: string },
  ) => {
    const msg = messages.find((m) => m.id === messageId);
    if (action.kind === 'star') {
      await api.toggleStar(messageId, true);
      showToast('已拖拽添加星标');
    } else if (action.kind === 'archive') {
      if (msg) await handleArchive(msg);
      else await api.archiveMessage(messageId);
    } else if (action.kind === 'trash') {
      if (msg) await handleDelete(msg);
      else await api.deleteMessage(messageId);
    } else if (action.kind === 'folder') {
      await api.moveMessage(messageId, action.folderId, action.role);
      showToast('已移动邮件到目标文件夹', true);
    }
    await refreshMessages();
    await refreshBootstrap();
  };

  const openEditAccount = (acc: MailAccount) => {
    setEditingAccount(acc);
    setEditName(acc.displayName);
    setEditColor(acc.color);
    setEditSig(acc.signature ?? '');
  };

  // Global Windows keyboard shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (locked) return;
      const target = e.target as HTMLElement | null;
      const inInput = Boolean(target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.isContentEditable));
      const mod = e.ctrlKey || e.metaKey;

      if (mod && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setShowPalette((v) => !v);
        return;
      }
      if (mod && e.key.toLowerCase() === 'n') {
        e.preventDefault();
        openComposeNew();
        return;
      }
      if (mod && e.key.toLowerCase() === 'f' && !e.shiftKey && !e.altKey) {
        e.preventDefault();
        document.getElementById('unimail-search-input')?.focus();
        return;
      }
      if (mod && e.key.toLowerCase() === 'r' && !e.shiftKey) {
        e.preventDefault();
        void handleSyncAll();
        return;
      }
      if (mod && e.key.toLowerCase() === 'z' && !inInput) {
        e.preventDefault();
        void handleUndo();
        return;
      }
      if (inInput || composeInit || showAddAccount || editingAccount || showPalette || standaloneId) return;

      const curIdx = messages.findIndex((m) => m.id === selectedId);
      const curMsg = curIdx >= 0 ? messages[curIdx] : detail?.message;

      if (e.key === 'ArrowDown' && messages.length > 0) {
        e.preventDefault();
        setSelectedId(messages[Math.min(messages.length - 1, curIdx + 1)].id);
      } else if (e.key === 'ArrowUp' && messages.length > 0) {
        e.preventDefault();
        setSelectedId(messages[Math.max(0, curIdx - 1)].id);
      } else if (e.key === 'Enter' && curMsg) {
        e.preventDefault();
        setStandaloneId(curMsg.id);
      } else if ((e.key === 'Delete' || e.key === 'Backspace') && curMsg) {
        e.preventDefault();
        void handleDelete(curMsg);
      } else if (mod && e.key.toLowerCase() === 'e' && !e.shiftKey && curMsg) {
        e.preventDefault();
        void handleArchive(curMsg);
      } else if (mod && e.shiftKey && e.key.toLowerCase() === 'r' && curMsg) {
        e.preventDefault();
        void openReply(curMsg, false);
      } else if (mod && e.shiftKey && e.key.toLowerCase() === 'f' && curMsg) {
        e.preventDefault();
        void openForward(curMsg);
      } else if (mod && e.shiftKey && e.key.toLowerCase() === 'o' && curMsg) {
        e.preventDefault();
        setStandaloneId(curMsg.id);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [locked, messages, selectedId, detail, composeInit, showAddAccount, editingAccount, showPalette, standaloneId, openComposeNew, handleSyncAll, handleUndo, openReply, openForward]);

  if (!boot) {
    return (
      <div className="app-shell" style={{ alignItems: 'center', justifyContent: 'center', color: 'var(--ink-3)' }}>
        正在初始化 UniMail 工作台…
      </div>
    );
  }

  if (locked) {
    return (
      <div className="app-shell" style={{ alignItems: 'center', justifyContent: 'center', gap: 14 }}>
        <Lock size={34} style={{ color: 'var(--accent)' }} />
        <h2 style={{ fontSize: 18 }}>UniMail 隐私锁已启用</h2>
        <div style={{ display: 'flex', gap: 8 }}>
          <input
            autoFocus
            type="password"
            className="input-field"
            style={{ width: 200 }}
            placeholder="输入本地隐私 PIN 解锁"
            value={pinInput}
            onChange={(e) => {
              setPinInput(e.target.value);
              setPinError(false);
            }}
            onKeyDown={async (e) => {
              if (e.key === 'Enter') {
                const ok = await api.verifyPrivacyPIN(pinInput);
                if (ok) {
                  setLocked(false);
                  setPinInput('');
                } else {
                  setPinError(true);
                }
              }
            }}
          />
          <button
            type="button"
            className="btn btn-primary"
            onClick={async () => {
              const ok = await api.verifyPrivacyPIN(pinInput);
              if (ok) {
                setLocked(false);
                setPinInput('');
              } else {
                setPinError(true);
              }
            }}
          >
            解锁
          </button>
        </div>
        {pinError && <div style={{ color: '#e5484d', fontSize: 12.5 }}>PIN 密码不正确，请重试</div>}
      </div>
    );
  }

  const unreadInboxCount = boot.folders
    .filter((f) => f.role === 'inbox')
    .reduce((sum, f) => sum + f.unreadCount, 0);
  const starredCount = messages.filter((m) => m.isStarred).length;
  const todoCount = messages.filter((m) => m.label || m.note || m.snoozeUntil).length;
  const isDark = resolveDarkMode(boot.preferences.appearance);

  const navTitle =
    nav.kind === 'folder'
      ? nav.title
      : nav.kind === 'mailbox'
        ? {
            unifiedInbox: '统一收件箱',
            unread: '未读邮件',
            starred: '星标邮件',
            todos: '待办提醒',
            sent: '已发送',
            drafts: '草稿箱',
            archive: '归档',
            trash: '废纸篓',
          }[nav.view]
        : '效率工具';

  return (
    <div className="app-shell">
      {/* Ultra-slim macOS-style 38px Icon Top Bar */}
      <header className="topbar">
        <div className="topbar-left">
          <button
            type="button"
            className="btn-icon"
            title={sidebarHidden ? '展开侧边栏' : '收起侧边栏'}
            onClick={() => setSidebarHidden((v) => !v)}
          >
            <PanelLeft size={15} />
          </button>
          <span style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--ink-2)', marginLeft: 2 }}>UniMail</span>
        </div>

        <div className="topbar-right">
          <button type="button" className="btn-icon" title="立即同步全部邮箱 (Ctrl+R)" onClick={() => void handleSyncAll()} disabled={syncing}>
            <RefreshCw size={15} className={syncing ? 'spin' : ''} />
          </button>
          <button type="button" className="btn-icon" title="撰写新邮件 (Ctrl+N)" onClick={() => openComposeNew()}>
            <PenSquare size={15} />
          </button>
          <button type="button" className="btn-icon" title="命令面板 (Ctrl+K)" onClick={() => setShowPalette(true)}>
            <Command size={15} />
          </button>
          <button type="button" className="btn-icon" title="添加邮箱账号" onClick={() => setShowAddAccount(true)}>
            <Plus size={15} />
          </button>
          <button
            type="button"
            className="btn-icon"
            title={isDark ? '切换浅色模式' : '切换深色模式'}
            onClick={() => void updatePrefs({ appearance: isDark ? 'light' : 'dark' })}
          >
            {isDark ? <Sun size={15} /> : <Moon size={15} />}
          </button>
          <button
            type="button"
            className="btn-icon"
            title="外观与系统偏好设置"
            onClick={() => setNav({ kind: 'tool', tool: 'themes' })}
          >
            <SlidersHorizontal size={15} />
          </button>
          {boot.preferences.privacyPinHash && (
            <button type="button" className="btn-icon" title="立即锁定" onClick={() => setLocked(true)}>
              <Lock size={14} />
            </button>
          )}
        </div>
      </header>

      {/* Auto-Update Banner (only visible when a newer version is detected) */}
      {updateResult?.hasUpdate && updateResult.release && (
        <div
          style={{
            padding: '7px 16px',
            background: 'var(--accent-soft)',
            borderBottom: '1px solid var(--hairline)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            gap: 12,
            fontSize: 12.5,
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 }}>
            <ArrowDownCircle size={15} style={{ color: 'var(--accent)', flexShrink: 0 }} />
            <strong>发现新版本 UniMail v{updateResult.release.version}</strong>
            {updateResult.release.notes && (
              <span style={{ color: 'var(--ink-2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {updateResult.release.notes}
              </span>
            )}
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexShrink: 0 }}>
            <button
              type="button"
              className="btn btn-primary"
              style={{ padding: '3px 12px', fontSize: 12 }}
              disabled={downloadingUpdate}
              onClick={async () => {
                setDownloadingUpdate(true);
                showToast('正在后台下载更新包并校验 SHA-256…');
                try {
                  await api.downloadAndInstallUpdate(updateResult.release!.downloadUrl, updateResult.release!.sha256 ?? '');
                  showToast('下载完成，正在启动安装向导…');
                } catch (e) {
                  showToast(`自动更新失败：${String(e)}`);
                } finally {
                  setDownloadingUpdate(false);
                }
              }}
            >
              {downloadingUpdate ? '下载中…' : '一键下载并安装'}
            </button>
            <button type="button" className="btn-icon" style={{ width: 22, height: 22 }} onClick={() => setUpdateResult(null)} title="稍后提醒">
              <X size={13} />
            </button>
          </div>
        </div>
      )}

      {/* Main 3-Pane / Inline Tool Workspace */}
      <main className="workspace-body">
        {!focusMode && !sidebarHidden && (
          <Sidebar
            accounts={boot.accounts}
            folders={boot.folders}
            nav={nav}
            unreadInboxCount={unreadInboxCount}
            starredCount={starredCount}
            todoCount={todoCount}
            attachmentCount={attachmentCount}
            templateCount={templates.length}
            syncing={syncing}
            autoSyncMinutes={boot.preferences.autoSyncInterval}
            onSelectNav={(next) => {
              setNav(next);
              setFocusMode(false);
            }}
            onAddAccount={() => setShowAddAccount(true)}
            onEditAccount={openEditAccount}
            onSyncAll={() => void handleSyncAll()}
            onDropMessage={(id, act) => void handleDropMessage(id, act)}
            onExitDemo={async () => {
              await api.exitDemoWorkspace();
              await refreshBootstrap();
              await refreshMessages();
              showToast('已退出演示工作台');
            }}
            onLoadDemo={async () => {
              await api.loadDemoWorkspace();
              await refreshBootstrap();
              await refreshMessages();
              showToast('已加载 4 账号演示工作台');
            }}
          />
        )}

        {nav.kind === 'tool' ? (
          <section className="detail-pane">
            <WorkspaceTools
              tool={nav.tool}
              accounts={boot.accounts}
              prefs={boot.preferences}
              mcpInfo={boot.mcp}
              onUpdatePrefs={(p) => void updatePrefs(p)}
              onComposeWith={(opts) => openComposeNew(opts)}
              onToast={(m) => showToast(m)}
              onRefreshMail={() => {
                void refreshMessages();
                void refreshBootstrap();
              }}
            />
          </section>
        ) : (
          <>
            {!focusMode && (
              <MessageList
                title={navTitle}
                messages={messages}
                accounts={boot.accounts}
                selectedId={selectedId}
                searchText={searchText}
                filter={filter}
                accountFilterId={accountFilterId}
                prefs={boot.preferences}
                onSearchChange={setSearchText}
                onFilterChange={setFilter}
                onAccountFilterChange={setAccountFilterId}
                onSelectMessage={(m) => setSelectedId(m.id)}
                onOpenStandalone={(m) => setStandaloneId(m.id)}
                onToggleRead={(m) => void handleToggleRead(m)}
                onToggleStar={(m) => void handleToggleStar(m)}
                onBatchAction={(ids, act) => void handleBatchAction(ids, act)}
                onCopyHighlight={(val, lbl) => {
                  void navigator.clipboard.writeText(val);
                  showToast(`已复制 ${lbl}`);
                }}
                onUpdatePrefs={(p) => void updatePrefs(p)}
              />
            )}

            <MessageDetail
              detail={detail}
              account={boot.accounts.find((a) => a.id === detail?.message.accountId)}
              isDark={isDark}
              focusMode={focusMode}
              onToggleFocus={() => setFocusMode((v) => !v)}
              onReply={(m, all) => void openReply(m, all)}
              onForward={(m) => void openForward(m)}
              onArchive={(m) => void handleArchive(m)}
              onDelete={(m) => void handleDelete(m)}
              onToggleStar={(m) => void handleToggleStar(m)}
              onToggleRead={(m) => void handleToggleRead(m)}
              onOpenStandalone={(m) => setStandaloneId(m.id)}
              onCopyHighlight={(val, lbl) => {
                void navigator.clipboard.writeText(val);
                showToast(`已复制 ${lbl}`);
              }}
              onSaveAttachment={async (attId) => {
                const dest = await api.saveAttachmentToDisk(attId);
                if (dest) showToast(`附件已保存至 ${dest}`);
              }}
              onQuickReplySend={async (m, text) => {
                const q = await api.buildQuotedReply(m.id, 'reply');
                const html = await api.composeFullHtml('', text, q.quotedHtml);
                await api.sendEmail({
                  accountId: m.accountId,
                  to: [m.from],
                  cc: [],
                  bcc: [],
                  subject: /^re:/i.test(m.subject) ? m.subject : `Re: ${m.subject}`,
                  textBody: `${text}\n\n${q.quotedPlain}`,
                  htmlBody: html,
                  inReplyTo: m.messageIdHeader,
                  references: [m.references, m.messageIdHeader].filter(Boolean).join(' '),
                  attachments: q.inlineAttachments,
                });
                showToast('快捷回复已发送');
              }}
              onUpdateMeta={async (id, label, note, snoozeISO) => {
                await api.updateMessageMeta(id, label, note, snoozeISO);
                await refreshMessages();
                if (selectedId === id) {
                  const res = await api.getMessageDetail(id);
                  setDetail(res);
                }
                showToast('已更新邮件标签与备注');
              }}
              onJumpToMessage={(m) => setSelectedId(m.id)}
            />
          </>
        )}
      </main>

      {/* Account Edit / Signature / Delete Modal */}
      {editingAccount && (
        <div className="modal-backdrop" onClick={() => setEditingAccount(null)}>
          <div className="modal-window" style={{ width: 'min(480px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
              <strong>管理账号 · {editingAccount.emailAddress}</strong>
              <button type="button" className="btn-icon" onClick={() => setEditingAccount(null)}><X size={15} /></button>
            </div>
            <div style={{ padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
              <div>
                <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>账号显示名称</label>
                <input className="input-field" value={editName} onChange={(e) => setEditName(e.target.value)} />
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                <span style={{ fontSize: 12, color: 'var(--ink-2)' }}>账号色标：</span>
                {(Object.keys(ACCOUNT_COLOR_HEX) as AccountColor[]).map((c) => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setEditColor(c)}
                    style={{
                      width: 18,
                      height: 18,
                      borderRadius: '50%',
                      border: editColor === c ? '2.5px solid var(--ink)' : '1px solid transparent',
                      background: ACCOUNT_COLOR_HEX[c],
                    }}
                  />
                ))}
              </div>
              <div>
                <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>发件默认签名</label>
                <textarea className="input-field" rows={3} placeholder="例如：Best regards, Alex" value={editSig} onChange={(e) => setEditSig(e.target.value)} />
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: 6 }}>
                <button
                  type="button"
                  className="btn btn-danger"
                  onClick={async () => {
                    await api.deleteAccount(editingAccount.id);
                    setEditingAccount(null);
                    await refreshBootstrap();
                    await refreshMessages();
                    showToast(`已移除账号 ${editingAccount.emailAddress}`);
                  }}
                >
                  <Trash2 size={13} /> 移除此账号
                </button>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="btn" onClick={() => setEditingAccount(null)}>取消</button>
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={async () => {
                      await api.updateAccountMeta(editingAccount.id, editName, editColor, editSig);
                      setEditingAccount(null);
                      await refreshBootstrap();
                      showToast('已保存账号设置');
                    }}
                  >
                    保存
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {composeInit && (
        <ComposeModal
          init={composeInit}
          accounts={boot.accounts}
          templates={templates}
          onClose={() => setComposeInit(null)}
          onSent={(m) => {
            showToast(m);
            void refreshMessages();
          }}
        />
      )}

      {showAddAccount && (
        <AddAccountModal
          providers={boot.providers}
          onClose={() => setShowAddAccount(false)}
          onSaved={async (acc) => {
            await refreshBootstrap();
            await refreshMessages();
            showToast(`已添加账号 ${acc.emailAddress}，正在后台同步`);
          }}
        />
      )}

      {showPalette && (
        <CommandPalette
          messages={messages}
          onClose={() => setShowPalette(false)}
          onCompose={() => openComposeNew()}
          onSyncAll={() => void handleSyncAll()}
          onSelectNav={(t) => setNav(t)}
          onSelectMessage={(m) => {
            setNav({ kind: 'mailbox', view: 'unifiedInbox' });
            setSelectedId(m.id);
          }}
          onSwitchTheme={(id: VisualVibeId) => {
            void updatePrefs({ visualVibe: id });
            showToast('已切换主题');
          }}
        />
      )}

      {standaloneId && (
        <StandaloneReaderModal
          messageId={standaloneId}
          allMessages={messages}
          accounts={boot.accounts}
          onClose={() => setStandaloneId(null)}
          onNavigateId={(id) => setStandaloneId(id)}
          onReply={(m, all) => {
            setStandaloneId(null);
            void openReply(m, all);
          }}
          onForward={(m) => {
            setStandaloneId(null);
            void openForward(m);
          }}
          onArchive={(m) => void handleArchive(m)}
          onDelete={(m) => void handleDelete(m)}
        />
      )}

      {toast && (
        <div className="toast-banner">
          <span>{toast.text}</span>
          {toast.canUndo && (
            <button
              type="button"
              onClick={() => void handleUndo()}
              style={{
                border: 'none',
                background: 'rgba(255,255,255,0.18)',
                color: 'inherit',
                borderRadius: 99,
                padding: '3px 10px',
                fontSize: 12,
                fontWeight: 600,
                display: 'inline-flex',
                alignItems: 'center',
                gap: 4,
              }}
            >
              <Undo2 size={12} /> 撤销
            </button>
          )}
        </div>
      )}
    </div>
  );
};
