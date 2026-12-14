import React, { Suspense, lazy, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  PenSquare, RefreshCw, Command, Plus, Lock, Undo2, Sun, Moon,
  PanelLeft, SlidersHorizontal, Trash2, X, ArrowDownCircle, Globe, Check, Keyboard,
  Minus, Square, Copy as RestoreIcon, Send, CheckCircle2, AlertCircle,
} from 'lucide-react';
import {
  AccountColor, AppLanguagePref, AppPreferences, BootstrapPayload, ComposeDraftInit, ContactSummary, MailAccount, MailFolder, MailMessage,
  MailTemplate, MessageDetailResult, SendEmailRequest, SidebarNavTarget, SyncAccountStatus, UpdateCheckResult, UpdateProgress, VisualVibeId,
} from './types/mail';
import { api } from './services/bridge';
import { ACCOUNT_COLOR_HEX, applyThemeVariables, resolveDarkMode } from './themes/themes';
import { Sidebar } from './components/Sidebar';
import { MessageList } from './components/MessageList';
import { MessageDetail } from './components/MessageDetail';
import { LANGUAGE_LABELS, normalizeLangPref, resolveLanguage, resolveSystemLang, useI18n } from './i18n';

// Secondary surfaces are code-split so the first paint only parses the 3-pane mail core
const ComposeModal = lazy(() => import('./components/ComposeModal').then((m) => ({ default: m.ComposeModal })));
const AddAccountModal = lazy(() => import('./components/AddAccountModal').then((m) => ({ default: m.AddAccountModal })));
const CommandPalette = lazy(() => import('./components/CommandPalette').then((m) => ({ default: m.CommandPalette })));
const StandaloneReaderModal = lazy(() => import('./components/StandaloneReaderModal').then((m) => ({ default: m.StandaloneReaderModal })));
const WorkspaceTools = lazy(() => import('./components/tools/WorkspaceTools').then((m) => ({ default: m.WorkspaceTools })));

const SIDEBAR_WIDTH_KEY = 'unimail.sidebarWidth';
const LIST_WIDTH_KEY = 'unimail.listWidth';

function readClampedWidth(key: string, fallback: number, min: number, max: number): number {
  try {
    const raw = Number(localStorage.getItem(key));
    if (Number.isFinite(raw) && raw >= min && raw <= max) return raw;
  } catch {
    // ignore
  }
  return fallback;
}

export const App: React.FC = () => {
  const { pref: langPref, lang, setPref: setLangPref, t, tr } = useI18n();

  const [boot, setBoot] = useState<BootstrapPayload | null>(null);
  const [nav, setNav] = useState<SidebarNavTarget>({ kind: 'mailbox', view: 'unifiedInbox' });
  const [messages, setMessages] = useState<MailMessage[]>([]);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [multiMode, setMultiMode] = useState(false);
  const [checkedIds, setCheckedIds] = useState<string[]>([]);
  const [selectionAnchorId, setSelectionAnchorId] = useState<string | null>(null);
  const visibleIdsRef = useRef<string[]>([]);
  const [detail, setDetail] = useState<MessageDetailResult | null>(null);
  const [loadingDetail, setLoadingDetail] = useState(false);
  const [contacts, setContacts] = useState<ContactSummary[]>([]);
  const detailCacheRef = useRef<Map<string, MessageDetailResult>>(new Map());
  const contactsLoadedRef = useRef(false);
  const [searchText, setSearchText] = useState('');
  const [filter, setFilter] = useState<'all' | 'unread' | 'starred' | 'attachments'>('all');
  const [accountFilterId, setAccountFilterId] = useState('');
  const [focusMode, setFocusMode] = useState(false);
  const [sidebarHidden, setSidebarHidden] = useState(false);
  const [syncing, setSyncing] = useState(false);

  // Resizable 3-pane widths (persisted in localStorage)
  const [sidebarWidth, setSidebarWidth] = useState<number>(() => readClampedWidth(SIDEBAR_WIDTH_KEY, 228, 180, 340));
  const [listWidth, setListWidth] = useState<number>(() => readClampedWidth(LIST_WIDTH_KEY, 336, 260, 520));
  const [draggingPane, setDraggingPane] = useState<'sidebar' | 'list' | null>(null);

  const [templates, setTemplates] = useState<MailTemplate[]>([]);
  const [attachmentCount, setAttachmentCount] = useState(0);
  const [composeInit, setComposeInit] = useState<ComposeDraftInit | null>(null);
  const [composeKey, setComposeKey] = useState(0);
  const [showAddAccount, setShowAddAccount] = useState(false);
  const [editingAccount, setEditingAccount] = useState<MailAccount | null>(null);
  const [editName, setEditName] = useState('');
  const [editColor, setEditColor] = useState<AccountColor>('blue');
  const [editSig, setEditSig] = useState('');

  const [showPalette, setShowPalette] = useState(false);
  const [showShortcuts, setShowShortcuts] = useState(false);
  const [showLangMenu, setShowLangMenu] = useState(false);
  const [standaloneId, setStandaloneId] = useState<string | null>(null);

  const [locked, setLocked] = useState(false);
  const [pinInput, setPinInput] = useState('');
  const [pinError, setPinError] = useState(false);

  const [toast, setToast] = useState<{ text: string; canUndo?: boolean } | null>(null);
  const [updateResult, setUpdateResult] = useState<UpdateCheckResult | null>(null);
  const [updateProgress, setUpdateProgress] = useState<UpdateProgress | null>(null);
  const [updateNoticeDialog, setUpdateNoticeDialog] = useState<{ title: string; body: string; isError?: boolean } | null>(null);
  const [downloadingUpdate, setDownloadingUpdate] = useState(false);
  const [syncStatusByAccount, setSyncStatusByAccount] = useState<Record<string, SyncAccountStatus>>({});
  const [loadingOlder, setLoadingOlder] = useState(false);
  const [isMaximised, setIsMaximised] = useState(false);
  const [pendingSend, setPendingSend] = useState<{
    req: SendEmailRequest;
    reopenDraft: ComposeDraftInit;
    secondsLeft: number;
  } | null>(null);
  const pendingSendRef = useRef<{
    req: SendEmailRequest;
    reopenDraft: ComposeDraftInit;
    intervalId: number;
  } | null>(null);
  const toastTimer = useRef<number | null>(null);
  const markReadTimer = useRef<number | null>(null);
  const markReadTimerMsgIdRef = useRef<string | null>(null);
  const querySeqRef = useRef(0);
  const langMenuRef = useRef<HTMLDivElement>(null);
  const templatesLoadedRef = useRef(false);
  const lastTrayLangRef = useRef('');
  const syncRefreshTimerRef = useRef<number | null>(null);
  const searchDebounceTimerRef = useRef<number | null>(null);
  const bootRef = useRef<BootstrapPayload | null>(null);
  bootRef.current = boot;
  const messagesRef = useRef<MailMessage[]>(messages);
  messagesRef.current = messages;
  const navRef = useRef<SidebarNavTarget>(nav);
  navRef.current = nav;
  const composeInitRef = useRef<ComposeDraftInit | null>(composeInit);
  composeInitRef.current = composeInit;

  const openComposeWithInit = useCallback((next: ComposeDraftInit) => {
    setComposeKey((k) => k + 1);
    setComposeInit(next);
  }, []);

  const showToast = useCallback((text: string, canUndo = false) => {
    setToast({ text, canUndo });
    if (toastTimer.current) window.clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToast(null), 3200);
  }, []);

  // Suppress default WebView2 browser context menu on non-editable chrome so Windows feels 100% native
  useEffect(() => {
    const onGlobalCtx = (e: MouseEvent) => {
      const target = e.target as HTMLElement | null;
      if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.isContentEditable)) {
        return;
      }
      const sel = window.getSelection()?.toString();
      if (sel && sel.trim().length > 0) return;
      e.preventDefault();
    };
    window.addEventListener('contextmenu', onGlobalCtx);
    return () => window.removeEventListener('contextmenu', onGlobalCtx);
  }, []);

  // Sync maximized icon state on mount & resize (debounced to avoid IPC flood per resize pixel)
  useEffect(() => {
    let resizeTimer: number | null = null;
    const checkMax = () => {
      void api.windowIsMaximised().then(setIsMaximised).catch(() => {});
    };
    const onResize = () => {
      if (resizeTimer) window.clearTimeout(resizeTimer);
      resizeTimer = window.setTimeout(checkMax, 160);
    };
    checkMax();
    window.addEventListener('resize', onResize);
    return () => {
      if (resizeTimer) window.clearTimeout(resizeTimer);
      window.removeEventListener('resize', onResize);
    };
  }, []);

  // Close language dropdown on outside click
  useEffect(() => {
    if (!showLangMenu) return;
    const onDocDown = (e: MouseEvent) => {
      if (langMenuRef.current && !langMenuRef.current.contains(e.target as Node)) {
        setShowLangMenu(false);
      }
    };
    window.addEventListener('mousedown', onDocDown);
    return () => window.removeEventListener('mousedown', onDocDown);
  }, [showLangMenu]);

  // Split-pane resize drag handling
  const startResize = (pane: 'sidebar' | 'list', e: React.MouseEvent) => {
    e.preventDefault();
    const startX = e.clientX;
    const startWidth = pane === 'sidebar' ? sidebarWidth : listWidth;
    setDraggingPane(pane);
    document.body.classList.add('is-resizing');

    let latest = startWidth;
    let rafId: number | null = null;
    const onMove = (ev: MouseEvent) => {
      const delta = ev.clientX - startX;
      latest = pane === 'sidebar'
        ? Math.min(340, Math.max(180, startWidth + delta))
        : Math.min(520, Math.max(260, startWidth + delta));
      if (rafId != null) return;
      rafId = requestAnimationFrame(() => {
        rafId = null;
        if (pane === 'sidebar') setSidebarWidth(latest);
        else setListWidth(latest);
      });
    };

    const onUp = () => {
      if (rafId != null) cancelAnimationFrame(rafId);
      window.removeEventListener('mousemove', onMove);
      window.removeEventListener('mouseup', onUp);
      document.body.classList.remove('is-resizing');
      setDraggingPane(null);
      try {
        localStorage.setItem(pane === 'sidebar' ? SIDEBAR_WIDTH_KEY : LIST_WIDTH_KEY, String(Math.round(latest)));
      } catch {
        // ignore
      }
    };

    window.addEventListener('mousemove', onMove);
    window.addEventListener('mouseup', onUp);
  };

  const refreshBootstrap = useCallback(async () => {
    try {
      const data = await api.getBootstrap();
      setBoot(data);
      if (typeof data.attachmentCount === 'number') {
        setAttachmentCount(data.attachmentCount);
      }
      applyThemeVariables(data.preferences.visualVibe, data.preferences.appearance);
      const prefLang = normalizeLangPref(data.preferences.language);
      setLangPref(prefLang);
      const resolvedLang = resolveLanguage(prefLang);
      if (lastTrayLangRef.current !== resolvedLang) {
        lastTrayLangRef.current = resolvedLang;
        void api.setTrayLanguage(resolvedLang).catch(() => {});
      }
      if (!templatesLoadedRef.current) {
        templatesLoadedRef.current = true;
        void api.getTemplates().then(setTemplates).catch(() => {});
      }
      if (!contactsLoadedRef.current) {
        contactsLoadedRef.current = true;
        void api.getContacts().then(setContacts).catch(() => {});
      }
      return data;
    } catch (e) {
      console.error('Bootstrap failed:', e);
      return null;
    }
  }, [setLangPref]);

  const selectedIdRef = useRef<string | null>(selectedId);
  selectedIdRef.current = selectedId;
  // Only allow auto-mark-read when the user explicitly selected a message (click / keyboard / command palette),
  // NEVER when refreshMessages() auto-selects list[0] on launch, sync, folder switch, or archive/delete!
  const allowAutoReadIdRef = useRef<string | null>(null);

  const selectMessageByUser = useCallback((id: string | null) => {
    allowAutoReadIdRef.current = id;
    setSelectedId(id);
  }, []);

  const refreshMessages = useCallback(
    async (currentNav = nav, currentSearch = searchText, currentFilter = filter, currentAcc = accountFilterId) => {
      if (currentNav.kind === 'tool') {
        querySeqRef.current += 1;
        return;
      }
      const seq = ++querySeqRef.current;
      try {
        const list = await api.queryMessages({
          view: currentNav.kind === 'folder' ? 'folder' : currentNav.view,
          accountId: currentNav.kind === 'folder' ? currentNav.accountId : currentAcc,
          folderId: currentNav.kind === 'folder' ? currentNav.folderId : '',
          searchText: currentSearch,
          filter: currentFilter,
        });
        if (seq !== querySeqRef.current) return;
        setMessages(list);
        const curSel = selectedIdRef.current;
        if (list.length > 0 && (!curSel || !list.some((m) => m.id === curSel))) {
          allowAutoReadIdRef.current = null;
          setSelectedId(list[0].id);
        } else if (list.length === 0) {
          allowAutoReadIdRef.current = null;
          setSelectedId(null);
          setDetail(null);
        }
      } catch (e) {
        console.error('Query messages failed:', e);
      }
    },
    [nav, searchText, filter, accountFilterId],
  );

  const refreshBootstrapRef = useRef(refreshBootstrap);
  refreshBootstrapRef.current = refreshBootstrap;
  const refreshMessagesRef = useRef(refreshMessages);
  refreshMessagesRef.current = refreshMessages;
  const showToastRef = useRef(showToast);
  showToastRef.current = showToast;
  const trRef = useRef(tr);
  trRef.current = tr;

  useEffect(() => {
    void refreshBootstrap().then((data) => {
      if (data?.preferences.lockOnLaunch && data.preferences.privacyPinHash) {
        setLocked(true);
      }
    });
  }, [refreshBootstrap]);

  // Register Wails runtime event listeners ONCE on mount (zero teardown/re-subscribe churn!)
  useEffect(() => {
    const scheduleCoalescedSyncRefresh = () => {
      if (syncRefreshTimerRef.current) return;
      syncRefreshTimerRef.current = window.setTimeout(() => {
        syncRefreshTimerRef.current = null;
        detailCacheRef.current.clear();
        void refreshBootstrapRef.current();
        void refreshMessagesRef.current();
        void api.getContacts().then(setContacts).catch(() => {});
      }, 450);
    };

    const unsub1 = window.runtime?.EventsOn?.('mail:synced', scheduleCoalescedSyncRefresh);
    const unsubStatus = window.runtime?.EventsOn?.('mail:sync-status', (payload: unknown) => {
      const st = payload as SyncAccountStatus;
      if (st?.accountId) {
        setSyncStatusByAccount((prev) => {
          const cur = prev[st.accountId];
          if (cur && cur.status === st.status && cur.error === st.error) return prev;
          return { ...prev, [st.accountId]: st };
        });
      }
    });
    const unsubArrivals = window.runtime?.EventsOn?.('mail:new-arrivals', (payload: unknown) => {
      const p = payload as { count?: number; accountEmail?: string; latestSubject?: string };
      if (p?.count && p.count > 0) {
        showToastRef.current(
          trRef.current(
            `收到 ${p.count} 封新邮件${p.latestSubject ? `：${p.latestSubject}` : ''}`,
            `${p.count} new email${p.count === 1 ? '' : 's'}${p.latestSubject ? `: ${p.latestSubject}` : ''}`,
            `新着 ${p.count} 件${p.latestSubject ? `：${p.latestSubject}` : ''}`,
          ),
        );
      }
    });
    const unsubCompose = window.runtime?.EventsOn?.('app:open-compose', () => {
      if (composeInitRef.current) return;
      setComposeKey((k) => k + 1);
      setComposeInit({
        mode: 'new',
        accountId: bootRef.current?.accounts[0]?.id || '',
        to: [],
        cc: [],
        subject: '',
        bodyText: '',
      });
    });
    const unsub2 = window.runtime?.EventsOn?.('app:update-available', (payload: unknown) => {
      const res = payload as UpdateCheckResult;
      if (res?.hasUpdate) setUpdateResult(res);
    });
    const unsubProgress = window.runtime?.EventsOn?.('app:update-progress', (payload: unknown) => {
      const p = payload as UpdateProgress;
      if (p) setUpdateProgress(p);
    });
    const unsubReady = window.runtime?.EventsOn?.('app:update-ready', (payload: unknown) => {
      const res = payload as UpdateCheckResult;
      if (res?.hasUpdate) {
        setUpdateResult({ ...res, readyToRestart: true });
        setUpdateProgress(null);
      }
    });
    const unsub3 = window.runtime?.EventsOn?.('app:update-checked', (payload: unknown) => {
      const res = payload as UpdateCheckResult;
      if (!res || res.hasUpdate) return;
      if (typeof res.message === 'string' && res.message.startsWith('ERROR:')) {
        const errDetail = res.message.slice(6);
        setUpdateNoticeDialog({
          title: trRef.current('检查更新失败', 'Update Check Failed', 'アップデート確認失敗'),
          body: trRef.current(`无法连接到更新服务器：${errDetail}`, `Could not reach update server: ${errDetail}`, `更新サーバーに接続できませんでした：${errDetail}`),
          isError: true,
        });
      } else {
        setUpdateNoticeDialog({
          title: trRef.current('当前已是最新版本', "You're Up to Date", '最新バージョンです'),
          body: trRef.current(
            `UniMail v${res.currentVersion}（Build ${res.currentBuild}）已是最新版本，无需更新。`,
            `UniMail v${res.currentVersion} (Build ${res.currentBuild}) is currently the newest version available.`,
            `UniMail v${res.currentVersion}（Build ${res.currentBuild}）は最新バージョンです。更新は不要です。`,
          ),
        });
      }
    });
    return () => {
      if (syncRefreshTimerRef.current) {
        window.clearTimeout(syncRefreshTimerRef.current);
        syncRefreshTimerRef.current = null;
      }
      if (typeof unsub1 === 'function') unsub1();
      if (typeof unsubStatus === 'function') unsubStatus();
      if (typeof unsubArrivals === 'function') unsubArrivals();
      if (typeof unsubCompose === 'function') unsubCompose();
      if (typeof unsub2 === 'function') unsub2();
      if (typeof unsubProgress === 'function') unsubProgress();
      if (typeof unsubReady === 'function') unsubReady();
      if (typeof unsub3 === 'function') unsub3();
    };
  }, []);

  const hasBoot = boot !== null;
  useEffect(() => {
    if (!hasBoot) return;
    if (searchDebounceTimerRef.current) {
      window.clearTimeout(searchDebounceTimerRef.current);
      searchDebounceTimerRef.current = null;
    }
    // Instant query on nav/filter switch or search clear; 180ms debounce while actively typing search
    if (searchText.trim() !== '') {
      searchDebounceTimerRef.current = window.setTimeout(() => {
        searchDebounceTimerRef.current = null;
        void refreshMessages();
      }, 180);
    } else {
      void refreshMessages();
    }
    return () => {
      if (searchDebounceTimerRef.current) {
        window.clearTimeout(searchDebounceTimerRef.current);
        searchDebounceTimerRef.current = null;
      }
    };
  }, [hasBoot, nav, searchText, filter, accountFilterId, refreshMessages]);

  const cacheDetailEntry = useCallback((id: string, res: MessageDetailResult) => {
    const cache = detailCacheRef.current;
    if (cache.has(id)) cache.delete(id);
    cache.set(id, res);
    if (cache.size > 25) {
      const oldestKey = cache.keys().next().value;
      if (oldestKey) cache.delete(oldestKey);
    }
  }, []);

  useEffect(() => {
    const clearMarkReadTimer = () => {
      if (markReadTimer.current) {
        window.clearTimeout(markReadTimer.current);
        markReadTimer.current = null;
        markReadTimerMsgIdRef.current = null;
      }
    };
    clearMarkReadTimer();
    if (!selectedId) {
      setDetail(null);
      setLoadingDetail(false);
      return;
    }
    let active = true;

    const scheduleAutoMarkRead = (res: MessageDetailResult | null) => {
      const curBoot = bootRef.current;
      // Guard: only auto-mark-read if the user explicitly selected THIS message AND the window is visible!
      if (
        res &&
        !res.message.isRead &&
        curBoot &&
        allowAutoReadIdRef.current === res.message.id &&
        document.visibilityState === 'visible'
      ) {
        const delay = curBoot.preferences.autoMarkReadDelay;
        if (delay >= 0) {
          markReadTimerMsgIdRef.current = res.message.id;
          markReadTimer.current = window.setTimeout(async () => {
            markReadTimer.current = null;
            markReadTimerMsgIdRef.current = null;
            if (
              !active ||
              selectedIdRef.current !== res.message.id ||
              allowAutoReadIdRef.current !== res.message.id ||
              document.visibilityState !== 'visible'
            ) {
              return;
            }
            allowAutoReadIdRef.current = null;
            try {
              await api.toggleRead(res.message.id, true);
            } catch {
              return;
            }
            setMessages((prev) => prev.map((m) => (m.id === res.message.id ? { ...m, isRead: true } : m)));
            setDetail((d) => {
              if (d && d.message.id === res.message.id) {
                const nextD = { ...d, message: { ...d.message, isRead: true } };
                cacheDetailEntry(res.message.id, nextD);
                return nextD;
              }
              return d;
            });
            // Optimistically decrement folder unread count without full bootstrap round-trip
            setBoot((prev) => {
              if (!prev) return prev;
              return {
                ...prev,
                folders: prev.folders.map((f) =>
                  f.id === res.message.folderId ? { ...f, unreadCount: Math.max(0, f.unreadCount - 1) } : f,
                ),
              };
            });
          }, delay * 1000);
        }
      }
    };

    const cached = detailCacheRef.current.get(selectedId);
    if (cached && cached.message.isBodyLoaded) {
      setDetail(cached);
      setLoadingDetail(false);
      scheduleAutoMarkRead(cached);
      return () => {
        active = false;
        clearMarkReadTimer();
      };
    }

    setLoadingDetail(true);
    void api.getMessageDetail(selectedId).then((res) => {
      if (!active) return;
      if (res) cacheDetailEntry(selectedId, res);
      setDetail(res);
      setLoadingDetail(false);
      scheduleAutoMarkRead(res);
    }).catch(() => {
      if (active) setLoadingDetail(false);
    });
    return () => {
      active = false;
      clearMarkReadTimer();
    };
  }, [selectedId, cacheDetailEntry]);

  const updatePrefs = useCallback(
    async (patch: Partial<AppPreferences>) => {
      if (!boot) return;
      const next: AppPreferences = { ...boot.preferences, ...patch };
      setBoot({ ...boot, preferences: next });
      applyThemeVariables(next.visualVibe, next.appearance);
      await api.savePreferences(next);
    },
    [boot],
  );

  const handleSwitchLanguage = useCallback(
    async (nextLang: AppLanguagePref) => {
      setLangPref(nextLang);
      setShowLangMenu(false);
      const resolved = resolveLanguage(nextLang);
      void api.setTrayLanguage(resolved).catch(() => {});
      await updatePrefs({ language: nextLang });
      const label =
        nextLang === 'system'
          ? resolved === 'zh-Hans'
            ? '语言已设为跟随系统（简体中文）'
            : resolved === 'ja'
              ? '言語をシステム連動（日本語）に設定しました'
              : 'Language set to Follow System (English)'
          : nextLang === 'zh-Hans'
            ? '已切换界面语言为简体中文'
            : nextLang === 'ja'
              ? '表示言語を日本語に切り替えました'
              : 'Switched language to English';
      showToast(label);
    },
    [setLangPref, updatePrefs, showToast],
  );

  const handleSyncAll = useCallback(async () => {
    if (syncing) return;
    setSyncing(true);
    try {
      const n = await api.syncAllAccounts();
      detailCacheRef.current.clear();
      await refreshBootstrap();
      await refreshMessages();
      showToast(
        n > 0
          ? tr(`同步完成，收到 ${n} 封新邮件`, `Sync complete: ${n} new email${n === 1 ? '' : 's'}`, `同期完了：新着 ${n} 件`)
          : t('全部邮箱已是最新状态'),
      );
    } catch (e) {
      const msg = String(e);
      if (/user is authenticated but not connected/i.test(msg)) {
        showToast(tr('Outlook 服务器正忙，稍后将自动重试', 'Outlook server is busy, will retry automatically', 'Outlook サーバーが混雑しています（自動で再試行します）'));
      } else {
        showToast(tr(`同步遇到问题：${msg}`, `Sync error: ${msg}`, `同期エラー：${msg}`));
      }
    } finally {
      setSyncing(false);
    }
  }, [syncing, refreshBootstrap, refreshMessages, showToast, t, tr]);

  const openComposeNew = useCallback(
    (opts?: { to?: string; subject?: string; body?: string }) => {
      const defaultAcc = accountFilterId || boot?.accounts[0]?.id || '';
      const acc = boot?.accounts.find((a) => a.id === defaultAcc);
      const sigSuffix = acc?.signature ? `\n\n--\n${acc.signature}` : '';
      openComposeWithInit({
        mode: 'new',
        accountId: defaultAcc,
        to: opts?.to ? [{ name: '', address: opts.to }] : [],
        cc: [],
        subject: opts?.subject ?? '',
        bodyText: (opts?.body ?? '') + sigSuffix,
      });
    },
    [accountFilterId, boot, openComposeWithInit],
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
      openComposeWithInit({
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
    [boot, openComposeWithInit],
  );

  const openForward = useCallback(
    async (msg: MailMessage) => {
      const q = await api.buildQuotedReply(msg.id, 'forward');
      const acc = boot?.accounts.find((a) => a.id === msg.accountId);
      const subj = /^fw[d]?:/i.test(msg.subject) ? msg.subject : `Fwd: ${msg.subject}`;
      const sigSuffix = acc?.signature ? `\n\n--\n${acc.signature}` : '';
      openComposeWithInit({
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
    [boot, openComposeWithInit],
  );

  const handleToggleRead = useCallback(
    async (msg: MailMessage) => {
      if (markReadTimer.current && (markReadTimerMsgIdRef.current === msg.id || allowAutoReadIdRef.current === msg.id)) {
        window.clearTimeout(markReadTimer.current);
        markReadTimer.current = null;
        markReadTimerMsgIdRef.current = null;
      }
      if (allowAutoReadIdRef.current === msg.id) {
        allowAutoReadIdRef.current = null;
      }
      const next = !msg.isRead;
      detailCacheRef.current.delete(msg.id);
      await api.toggleRead(msg.id, next);
      setMessages((prev) => prev.map((m) => (m.id === msg.id ? { ...m, isRead: next } : m)));
      setDetail((d) => (d && d.message.id === msg.id ? { ...d, message: { ...d.message, isRead: next } } : d));
      void refreshBootstrap();
    },
    [refreshBootstrap],
  );

  const handleToggleStar = useCallback(async (msg: MailMessage) => {
    const next = !msg.isStarred;
    detailCacheRef.current.delete(msg.id);
    await api.toggleStar(msg.id, next);
    setMessages((prev) => prev.map((m) => (m.id === msg.id ? { ...m, isStarred: next } : m)));
    setDetail((d) => (d && d.message.id === msg.id ? { ...d, message: { ...d.message, isStarred: next } } : d));
    setBoot((prev) =>
      prev && typeof prev.starredCount === 'number'
        ? { ...prev, starredCount: Math.max(0, prev.starredCount + (next ? 1 : -1)) }
        : prev,
    );
  }, []);

  const handleArchive = useCallback(
    async (msg: MailMessage) => {
      detailCacheRef.current.delete(msg.id);
      await api.archiveMessage(msg.id);
      await refreshMessages();
      await refreshBootstrap();
      showToast(tr(`已归档「${msg.subject}」`, `Archived "${msg.subject}"`, `アーカイブ済：「${msg.subject}」`), true);
    },
    [refreshMessages, refreshBootstrap, showToast, tr],
  );

  const handleDelete = useCallback(
    async (msg: MailMessage) => {
      detailCacheRef.current.delete(msg.id);
      await api.deleteMessage(msg.id);
      await refreshMessages();
      await refreshBootstrap();
      showToast(
        msg.folderRole === 'trash'
          ? t('已永久删除邮件')
          : tr(`已移入废纸篓「${msg.subject}」`, `Moved to Trash: "${msg.subject}"`, `ゴミ箱へ移動：「${msg.subject}」`),
        msg.folderRole !== 'trash',
      );
    },
    [refreshMessages, refreshBootstrap, showToast, t, tr],
  );

  const handleBatchAction = useCallback(
    async (ids: string[], action: 'read' | 'unread' | 'star' | 'archive' | 'delete') => {
      if (ids.length === 0) return;
      ids.forEach((id) => detailCacheRef.current.delete(id));
      const n = await api.batchAction(ids, action);
      setCheckedIds([]);
      setMultiMode(false);
      await refreshMessages();
      await refreshBootstrap();
      showToast(
        tr(`已批量处理 ${n} 封邮件`, `Updated ${n} email${n === 1 ? '' : 's'}`, `${n} 件を一括処理しました`),
        action === 'archive' || action === 'delete',
      );
    },
    [refreshMessages, refreshBootstrap, showToast, tr],
  );

  const handleUndo = useCallback(async () => {
    const label = await api.undoLastAction();
    if (label) {
      detailCacheRef.current.clear();
      await refreshMessages();
      await refreshBootstrap();
      showToast(lang === 'zh-Hans' ? label : tr(label, 'Action undone', '操作を元に戻しました'));
    }
  }, [refreshMessages, refreshBootstrap, showToast, lang, tr]);

  const handleDropMessage = useCallback(
    async (
      messageId: string,
      action: { kind: 'star' | 'archive' | 'trash' } | { kind: 'folder'; folderId: string; role: string },
    ) => {
      detailCacheRef.current.delete(messageId);
      const msg = messagesRef.current.find((m) => m.id === messageId);
      if (action.kind === 'star') {
        await api.toggleStar(messageId, true);
        showToast(t('已拖拽添加星标'));
      } else if (action.kind === 'archive') {
        if (msg) await handleArchive(msg);
        else await api.archiveMessage(messageId);
      } else if (action.kind === 'trash') {
        if (msg) await handleDelete(msg);
        else await api.deleteMessage(messageId);
      } else if (action.kind === 'folder') {
        await api.moveMessage(messageId, action.folderId, action.role);
        showToast(t('已移动邮件到目标文件夹'), true);
      }
      await refreshMessages();
      await refreshBootstrap();
    },
    [handleArchive, handleDelete, refreshMessages, refreshBootstrap, showToast, t],
  );

  const openEditAccount = useCallback((acc: MailAccount) => {
    setEditingAccount(acc);
    setEditName(acc.displayName);
    setEditColor(acc.color);
    setEditSig(acc.signature ?? '');
  }, []);

  const handleSyncAccount = useCallback(
    async (accountId: string) => {
      try {
        const n = await api.syncAccount(accountId);
        detailCacheRef.current.clear();
        await refreshBootstrap();
        await refreshMessages();
        showToast(
          n > 0
            ? tr(`同步完成，收到 ${n} 封新邮件`, `Sync complete: ${n} new email${n === 1 ? '' : 's'}`, `同期完了：新着 ${n} 件`)
            : t('全部邮箱已是最新状态'),
        );
      } catch (e) {
        showToast(tr(`同步失败：${String(e)}`, `Sync error: ${String(e)}`, `同期エラー：${String(e)}`));
      }
    },
    [refreshBootstrap, refreshMessages, showToast, t, tr],
  );

  const handleCreateFolder = useCallback(
    async (accountId: string, name: string) => {
      try {
        await api.createFolder(accountId, name);
        await refreshBootstrap();
        showToast(tr(`已创建文件夹「${name}」`, `Created folder "${name}"`, `フォルダ「${name}」を作成しました`));
      } catch (e) {
        showToast(tr(`创建文件夹失败：${String(e)}`, `Failed to create folder: ${String(e)}`, `フォルダ作成失敗：${String(e)}`));
      }
    },
    [refreshBootstrap, showToast, tr],
  );

  const handleRenameFolder = useCallback(
    async (accountId: string, folder: MailFolder, newName: string) => {
      try {
        await api.renameFolder(accountId, folder.id, newName);
        await refreshBootstrap();
        showToast(tr(`已重命名为「${newName}」`, `Renamed to "${newName}"`, `「${newName}」に変更しました`));
      } catch (e) {
        showToast(tr(`重命名失败：${String(e)}`, `Rename failed: ${String(e)}`, `名称変更失敗：${String(e)}`));
      }
    },
    [refreshBootstrap, showToast, tr],
  );

  const handleDeleteFolder = useCallback(
    async (accountId: string, folder: MailFolder) => {
      try {
        await api.deleteFolder(accountId, folder.id);
        detailCacheRef.current.clear();
        const curNav = navRef.current;
        const wasActive = curNav.kind === 'folder' && curNav.folderId === folder.id;
        if (wasActive) {
          setNav({ kind: 'mailbox', view: 'unifiedInbox' });
          await refreshBootstrap();
        } else {
          await refreshBootstrap();
          await refreshMessages();
        }
        showToast(tr(`已删除文件夹「${folder.displayName}」`, `Deleted folder "${folder.displayName}"`, `フォルダ「${folder.displayName}」を削除しました`));
      } catch (e) {
        showToast(tr(`删除文件夹失败：${String(e)}`, `Delete folder failed: ${String(e)}`, `フォルダ削除失敗：${String(e)}`));
      }
    },
    [refreshBootstrap, refreshMessages, showToast, tr],
  );

  const handleMarkAllRead = useCallback(
    async (view: string, accountId: string, folderId: string) => {
      detailCacheRef.current.clear();
      const n = await api.markAllRead(view, accountId, folderId);
      await refreshBootstrap();
      await refreshMessages();
      showToast(
        n > 0
          ? tr(`已将 ${n} 封邮件标为已读`, `Marked ${n} email${n === 1 ? '' : 's'} as read`, `${n} 件を既読にしました`)
          : tr('当前没有未读邮件', 'No unread emails', '未読メールはありません'),
      );
    },
    [refreshBootstrap, refreshMessages, showToast, tr],
  );

  const handleEmptyTrash = useCallback(
    async (accountId: string) => {
      detailCacheRef.current.clear();
      const n = await api.emptyTrash(accountId);
      await refreshBootstrap();
      await refreshMessages();
      showToast(
        tr(`已永久清空 ${n} 封废纸篓邮件`, `Permanently emptied ${n} email${n === 1 ? '' : 's'} from Trash`, `ゴミ箱の ${n} 件を完全に削除しました`),
      );
    },
    [refreshBootstrap, refreshMessages, showToast, tr],
  );

  const handleMoveMessage = useCallback(
    async (msg: MailMessage, folderId: string, role: string) => {
      detailCacheRef.current.delete(msg.id);
      await api.moveMessage(msg.id, folderId, role);
      await refreshMessages();
      await refreshBootstrap();
      showToast(t('已移动邮件到目标文件夹'), true);
    },
    [refreshMessages, refreshBootstrap, showToast, t],
  );

  const handleLoadOlder = useCallback(async () => {
    const curNav = navRef.current;
    if (curNav.kind !== 'folder' || loadingOlder) return;
    setLoadingOlder(true);
    try {
      const n = await api.loadOlderMessages(curNav.accountId, curNav.folderId);
      await refreshMessages();
      await refreshBootstrap();
      showToast(
        n > 0
          ? tr(`已拉取更早的 ${n} 封邮件`, `Loaded ${n} older email${n === 1 ? '' : 's'}`, `過去のメールを ${n} 件読み込みました`)
          : tr('已加载该文件夹全部历史邮件', 'All older emails in this folder are loaded', 'このフォルダの過去のメールはすべて読み込み済みです'),
      );
    } catch (e) {
      showToast(tr(`拉取失败：${String(e)}`, `Load failed: ${String(e)}`, `読み込み失敗：${String(e)}`));
    } finally {
      setLoadingOlder(false);
    }
  }, [loadingOlder, refreshMessages, refreshBootstrap, showToast, tr]);

  const handleResumeDraft = useCallback(
    async (msg: MailMessage) => {
      const full = await api.getMessageDetail(msg.id);
      const m = full?.message ?? msg;
      openComposeWithInit({
        mode: 'draft',
        accountId: m.accountId,
        to: m.to ?? [],
        cc: m.cc ?? [],
        bcc: m.bcc ?? [],
        subject: m.subject === '(无主题草稿)' ? '' : m.subject,
        bodyText: m.textBody || m.snippet || '',
        bodyHtml: m.htmlBody || undefined,
        inReplyTo: m.inReplyTo,
        references: m.references,
        draftMessageId: m.id,
      });
    },
    [openComposeWithInit],
  );

  const flushPendingSend = useCallback(async (req: SendEmailRequest) => {
    if (pendingSendRef.current) {
      window.clearInterval(pendingSendRef.current.intervalId);
      pendingSendRef.current = null;
    }
    setPendingSend(null);
    try {
      await api.sendEmail(req);
      await refreshMessages();
      await refreshBootstrap();
      showToast(t('邮件已发送'));
    } catch (e) {
      showToast(tr(`发送失败：${String(e)}`, `Send failed: ${String(e)}`, `送信失敗：${String(e)}`));
    }
  }, [refreshMessages, refreshBootstrap, showToast, t, tr]);

  const queueUndoableSend = useCallback((req: SendEmailRequest, reopenDraft: ComposeDraftInit) => {
    // If another send is still counting down, flush it immediately
    if (pendingSendRef.current) {
      const prevReq = pendingSendRef.current.req;
      window.clearInterval(pendingSendRef.current.intervalId);
      pendingSendRef.current = null;
      void api.sendEmail(prevReq);
    }
    const delay = Math.max(1, boot?.preferences.undoSendDelay ?? 5);
    let remaining = delay;
    setPendingSend({ req, reopenDraft, secondsLeft: remaining });
    const intervalId = window.setInterval(() => {
      remaining -= 1;
      if (remaining <= 0) {
        void flushPendingSend(req);
      } else {
        setPendingSend((cur) => (cur ? { ...cur, secondsLeft: remaining } : null));
      }
    }, 1000);
    pendingSendRef.current = { req, reopenDraft, intervalId };
  }, [boot?.preferences.undoSendDelay, flushPendingSend]);

  const cancelPendingSend = useCallback(() => {
    if (!pendingSendRef.current) return;
    const draft = pendingSendRef.current.reopenDraft;
    window.clearInterval(pendingSendRef.current.intervalId);
    pendingSendRef.current = null;
    setPendingSend(null);
    openComposeWithInit(draft);
    showToast(tr('已撤销发送，已恢复到编辑窗口', 'Send cancelled — draft restored', '送信を取り消しました'));
  }, [openComposeWithInit, showToast, tr]);

  // Stabilized callbacks for React.memo child panes (Sidebar, MessageList, MessageDetail, WorkspaceTools)
  const handleSelectNav = useCallback((next: SidebarNavTarget) => {
    if (next.kind === 'tool') {
      querySeqRef.current += 1;
    }
    setNav(next);
    setFocusMode(false);
    setMultiMode(false);
    setCheckedIds([]);
    setSelectionAnchorId(null);
    if (next.kind === 'folder') {
      const acc = bootRef.current?.accounts.find((a) => a.id === next.accountId);
      if (acc && !acc.isDemo) {
        void api.syncFolder(next.accountId, next.folderId).catch(() => {});
      }
    }
  }, []);

  const handleOpenAddAccount = useCallback(() => setShowAddAccount(true), []);

  const handleExitDemo = useCallback(async () => {
    detailCacheRef.current.clear();
    await api.exitDemoWorkspace();
    await refreshBootstrap();
    await refreshMessages();
    showToast(t('已退出演示工作台'));
  }, [refreshBootstrap, refreshMessages, showToast, t]);

  const handleLoadDemo = useCallback(async () => {
    detailCacheRef.current.clear();
    await api.loadDemoWorkspace();
    await refreshBootstrap();
    await refreshMessages();
    showToast(t('已加载 4 账号演示工作台'));
  }, [refreshBootstrap, refreshMessages, showToast, t]);

  const handleRefreshMail = useCallback(() => {
    detailCacheRef.current.clear();
    void refreshMessages();
    void refreshBootstrap();
    void api.getTemplates().then(setTemplates).catch(() => {});
    void api.getContacts().then(setContacts).catch(() => {});
  }, [refreshMessages, refreshBootstrap]);

  const handleSelectMessage = useCallback(
    (m: MailMessage) => {
      selectMessageByUser(m.id);
      setSelectionAnchorId(m.id);
    },
    [selectMessageByUser],
  );

  const handleSelectionChange = useCallback(
    (next: { multiMode: boolean; checkedIds: string[]; anchorId?: string | null; selectedId?: string | null }) => {
      setMultiMode(next.multiMode);
      setCheckedIds(next.checkedIds);
      if (next.anchorId !== undefined) setSelectionAnchorId(next.anchorId);
      if (next.selectedId !== undefined) {
        allowAutoReadIdRef.current = null;
        setSelectedId(next.selectedId);
      }
    },
    [],
  );

  const handleOpenStandalone = useCallback((m: MailMessage) => setStandaloneId(m.id), []);

  const handleEmptyAllTrash = useCallback(() => {
    void handleEmptyTrash('');
  }, [handleEmptyTrash]);

  const handleCopyHighlight = useCallback(
    (val: string, lbl: string) => {
      void navigator.clipboard.writeText(val);
      showToast(tr(`已复制 ${lbl}`, `Copied ${lbl}`, `${lbl} をコピーしました`));
    },
    [showToast, tr],
  );

  const handleToggleFocus = useCallback(() => setFocusMode((v) => !v), []);

  const handleSaveAttachment = useCallback(
    async (attId: string) => {
      const dest = await api.saveAttachmentToDisk(attId);
      if (dest) showToast(tr(`附件已保存至 ${dest}`, `Attachment saved to ${dest}`, `添付ファイルを ${dest} に保存しました`));
    },
    [showToast, tr],
  );

  const handleSaveAllAttachments = useCallback(
    async (msgId: string) => {
      const count = await api.saveAllAttachments(msgId);
      if (count > 0) {
        showToast(tr(`已批量保存 ${count} 个附件`, `Saved ${count} attachments`, `${count} 件の添付ファイルを保存しました`));
      }
    },
    [showToast, tr],
  );

  const handleExportEML = useCallback(
    async (msgId: string) => {
      const dest = await api.exportMessageEML(msgId);
      if (dest) showToast(tr(`已导出邮件至 ${dest}`, `Exported email to ${dest}`, `${dest} に書き出しました`));
    },
    [showToast, tr],
  );

  // "Load Images Once": never persist unblocked remote images into detailCacheRef, and guard async race
  const handleLoadRemoteImages = useCallback(async (msgId: string) => {
    const res = await api.getMessageDetailWithImages(msgId);
    if (res && selectedIdRef.current === msgId) {
      setDetail(res);
    }
  }, []);

  const handleQuickReplySend = useCallback(
    async (m: MailMessage, text: string) => {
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
      showToast(t('快捷回复已发送'));
    },
    [showToast, t],
  );

  const handleUpdateMeta = useCallback(
    async (id: string, label: string, note: string, snoozeISO: string) => {
      detailCacheRef.current.delete(id);
      await api.updateMessageMeta(id, label, note, snoozeISO);
      await refreshMessages();
      void refreshBootstrap();
      if (selectedIdRef.current === id) {
        const res = await api.getMessageDetail(id);
        if (res) cacheDetailEntry(id, res);
        if (selectedIdRef.current === id) {
          setDetail(res);
        }
      }
      showToast(t('已更新邮件标签与备注'));
    },
    [refreshMessages, refreshBootstrap, cacheDetailEntry, showToast, t],
  );

  const handleJumpToMessage = useCallback(
    (m: MailMessage) => {
      selectMessageByUser(m.id);
    },
    [selectMessageByUser],
  );

  const unreadInboxCount = useMemo(
    () => (boot?.folders ?? []).filter((f) => f.role === 'inbox').reduce((sum, f) => sum + f.unreadCount, 0),
    [boot?.folders],
  );
  const starredCount = useMemo(
    () => boot?.starredCount ?? messages.filter((m) => m.isStarred).length,
    [boot?.starredCount, messages],
  );
  const todoCount = useMemo(
    () => boot?.todoCount ?? messages.filter((m) => m.label || m.note || m.snoozeUntil).length,
    [boot?.todoCount, messages],
  );
  const previewHeader = useMemo(
    () => (selectedId ? messages.find((m) => m.id === selectedId) ?? null : null),
    [selectedId, messages],
  );
  const detailAccount = useMemo(() => {
    const accId = detail?.message.accountId ?? previewHeader?.accountId;
    return boot?.accounts.find((a) => a.id === accId);
  }, [boot?.accounts, detail?.message.accountId, previewHeader?.accountId]);

  // Global Windows + Single-Key Power Shortcuts
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (locked) return;
      const target = e.target as HTMLElement | null;
      const inInput = Boolean(
        target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.tagName === 'SELECT' || target.isContentEditable),
      );
      const mod = e.ctrlKey || e.metaKey;

      if (e.key === 'Escape') {
        if (updateNoticeDialog) { setUpdateNoticeDialog(null); return; }
        if (showShortcuts) { setShowShortcuts(false); return; }
        if (showLangMenu) { setShowLangMenu(false); return; }
        if (showPalette) { setShowPalette(false); return; }
        if (editingAccount) { setEditingAccount(null); return; }
        if (showAddAccount) { setShowAddAccount(false); return; }
        if (standaloneId) { setStandaloneId(null); return; }
        // ComposeModal handles its own Escape via window listener (auto-saving draft via handleSafeClose)
        if (composeInit) return;
        // Let child modals (attachment lightbox, headers, unsubscribe, folder dialog) handle Escape
        if (document.querySelector('.modal-backdrop')) return;
        if (multiMode || checkedIds.length > 0) {
          setMultiMode(false);
          setCheckedIds([]);
          return;
        }
        if (searchText) {
          setSearchText('');
          (document.getElementById('unimail-search-input') as HTMLInputElement | null)?.blur();
          return;
        }
        return;
      }

      const hasOpenModal = Boolean(document.querySelector('.modal-backdrop'));

      if (mod && e.key.toLowerCase() === 'a' && !inInput && !composeInit && !showAddAccount && !editingAccount && !showPalette && !standaloneId && !hasOpenModal && nav.kind !== 'tool') {
        const ordered = visibleIdsRef.current.length > 0 ? visibleIdsRef.current : messages.map((m) => m.id);
        if (ordered.length > 0) {
          e.preventDefault();
          setMultiMode(true);
          setCheckedIds(ordered);
        }
        return;
      }

      if (mod && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setShowPalette((v) => !v);
        return;
      }
      if (mod && e.key.toLowerCase() === 'n') {
        if (composeInit) return;
        e.preventDefault();
        openComposeNew();
        return;
      }
      if (mod && e.key.toLowerCase() === 'f' && !e.shiftKey && !e.altKey) {
        if (composeInit) return;
        e.preventDefault();
        document.getElementById('unimail-search-input')?.focus();
        return;
      }
      if (mod && e.key.toLowerCase() === 'r' && !e.shiftKey) {
        if (composeInit) return;
        e.preventDefault();
        void handleSyncAll();
        return;
      }
      if (mod && e.key.toLowerCase() === 'z' && !inInput && !composeInit && !hasOpenModal) {
        e.preventDefault();
        void handleUndo();
        return;
      }

      if (inInput || composeInit || showAddAccount || editingAccount || showPalette || standaloneId || hasOpenModal) return;

      // Toggle Keyboard Shortcut Guide with '?'
      if (!mod && !e.altKey && e.key === '?') {
        e.preventDefault();
        setShowShortcuts((v) => !v);
        return;
      }
      if (showShortcuts || updateNoticeDialog) return;

      // Guard all mailbox/message shortcuts when viewing a tool page so hidden emails are never acted on
      if (nav.kind === 'tool') return;

      const orderedIds = visibleIdsRef.current.length > 0 ? visibleIdsRef.current : messages.map((m) => m.id);
      const curIdx = selectedId ? orderedIds.indexOf(selectedId) : -1;
      const curMsg = messages.find((m) => m.id === selectedId) ?? detail?.message;

      // Shift + ArrowUp / ArrowDown extends contiguous range selection
      if (!mod && !e.altKey && e.shiftKey && (e.key === 'ArrowDown' || e.key === 'ArrowUp') && orderedIds.length > 0) {
        e.preventDefault();
        const delta = e.key === 'ArrowDown' ? 1 : -1;
        const anchor = selectionAnchorId || selectedId || orderedIds[0];
        const aIdx = orderedIds.indexOf(anchor);
        const startIdx = curIdx >= 0 ? curIdx : Math.max(0, aIdx);
        const targetIdx = Math.max(0, Math.min(orderedIds.length - 1, startIdx + delta));
        const lo = Math.min(aIdx >= 0 ? aIdx : targetIdx, targetIdx);
        const hi = Math.max(aIdx >= 0 ? aIdx : targetIdx, targetIdx);
        setSelectionAnchorId(anchor);
        setMultiMode(true);
        setCheckedIds(orderedIds.slice(lo, hi + 1));
        setSelectedId(orderedIds[targetIdx]);
        return;
      }

      // Single-key power shortcuts (no Ctrl/Meta/Alt)
      if (!mod && !e.altKey) {
        if (e.key === '/') {
          e.preventDefault();
          document.getElementById('unimail-search-input')?.focus();
          return;
        }
        if ((e.key === 'j' || e.key === 'ArrowDown') && orderedIds.length > 0) {
          e.preventDefault();
          const nextId = orderedIds[Math.min(orderedIds.length - 1, curIdx + 1)];
          setMultiMode(false);
          setCheckedIds([]);
          setSelectionAnchorId(nextId);
          selectMessageByUser(nextId);
          return;
        }
        if ((e.key === 'k' || e.key === 'ArrowUp') && orderedIds.length > 0) {
          e.preventDefault();
          const prevId = orderedIds[Math.max(0, curIdx - 1)];
          setMultiMode(false);
          setCheckedIds([]);
          setSelectionAnchorId(prevId);
          selectMessageByUser(prevId);
          return;
        }
        if (e.key === 'c' && !e.shiftKey) {
          e.preventDefault();
          openComposeNew();
          return;
        }
        if (e.key === 'Delete' || e.key === 'Backspace') {
          if (checkedIds.length > 0) {
            e.preventDefault();
            void handleBatchAction(checkedIds, 'delete');
            return;
          }
          if (curMsg) {
            e.preventDefault();
            void handleDelete(curMsg);
            return;
          }
        }
        if (e.key === 'e' && !e.shiftKey) {
          if (checkedIds.length > 0) {
            e.preventDefault();
            void handleBatchAction(checkedIds, 'archive');
            return;
          }
          if (curMsg) {
            e.preventDefault();
            void handleArchive(curMsg);
            return;
          }
        }
        if (e.key === 's' && !e.shiftKey) {
          if (checkedIds.length > 0) {
            e.preventDefault();
            void handleBatchAction(checkedIds, 'star');
            return;
          }
          if (curMsg) {
            e.preventDefault();
            void handleToggleStar(curMsg);
            return;
          }
        }
        if (curMsg) {
          if (e.key === 'r' && !e.shiftKey) {
            e.preventDefault();
            void openReply(curMsg, false);
            return;
          }
          if (e.key === 'a' && !e.shiftKey) {
            e.preventDefault();
            void openReply(curMsg, true);
            return;
          }
          if (e.key === 'f' && !e.shiftKey) {
            e.preventDefault();
            void openForward(curMsg);
            return;
          }
          if (e.key === 'u' && !e.shiftKey) {
            e.preventDefault();
            void handleToggleRead(curMsg);
            return;
          }
          if (e.key === 'Enter') {
            e.preventDefault();
            setStandaloneId(curMsg.id);
            return;
          }
        }
      }

      // Modifier-combo shortcuts
      if (mod) {
        if (e.key.toLowerCase() === 'e' && !e.shiftKey) {
          if (checkedIds.length > 0) {
            e.preventDefault();
            void handleBatchAction(checkedIds, 'archive');
            return;
          }
          if (curMsg) {
            e.preventDefault();
            void handleArchive(curMsg);
          }
        } else if (curMsg && e.shiftKey && e.key.toLowerCase() === 'r') {
          e.preventDefault();
          void openReply(curMsg, false);
        } else if (curMsg && e.shiftKey && e.key.toLowerCase() === 'f') {
          e.preventDefault();
          void openForward(curMsg);
        } else if (curMsg && e.shiftKey && e.key.toLowerCase() === 'o') {
          e.preventDefault();
          setStandaloneId(curMsg.id);
        }
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [
    locked, messages, selectedId, detail, composeInit, showAddAccount, editingAccount,
    showPalette, showShortcuts, updateNoticeDialog, showLangMenu, standaloneId, searchText, nav.kind,
    multiMode, checkedIds, selectionAnchorId,
    openComposeNew, handleSyncAll, handleUndo, openReply, openForward,
    handleArchive, handleDelete, handleToggleStar, handleToggleRead, handleBatchAction,
  ]);

  if (!boot) {
    return (
      <div className="app-shell" style={{ alignItems: 'center', justifyContent: 'center', color: 'var(--ink-3)' }}>
        {t('正在初始化 UniMail 工作台…')}
      </div>
    );
  }

  if (locked) {
    return (
      <div className="app-shell" style={{ alignItems: 'center', justifyContent: 'center', gap: 14 }}>
        <Lock size={34} style={{ color: 'var(--accent)' }} />
        <h2 style={{ fontSize: 18 }}>{t('UniMail 隐私锁已启用')}</h2>
        <div style={{ display: 'flex', gap: 8 }}>
          <input
            autoFocus
            type="password"
            className="input-field"
            style={{ width: 220 }}
            placeholder={t('输入本地隐私 PIN 解锁')}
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
            {t('解锁')}
          </button>
        </div>
        {pinError && <div style={{ color: '#e5484d', fontSize: 12.5 }}>{t('PIN 密码不正确，请重试')}</div>}
      </div>
    );
  }

  const isDark = resolveDarkMode(boot.preferences.appearance);
  const sysLangLabel = LANGUAGE_LABELS[resolveSystemLang()];

  const navTitle =
    nav.kind === 'folder'
      ? nav.title
      : nav.kind === 'mailbox'
        ? {
            unifiedInbox: t('统一收件箱'),
            unread: t('未读邮件'),
            starred: t('星标邮件'),
            todos: t('待办提醒'),
            sent: t('已发送'),
            drafts: t('草稿箱'),
            archive: t('归档'),
            trash: t('废纸篓'),
          }[nav.view]
        : t('效率工具');

  const langDropdownOptions: Array<{ id: AppLanguagePref; label: string; hint?: string }> = [
    { id: 'system', label: t('跟随系统'), hint: sysLangLabel },
    { id: 'zh-Hans', label: '简体中文' },
    { id: 'en', label: 'English' },
    { id: 'ja', label: '日本語' },
  ];

  return (
    <div className="app-shell">
      {/* Unified Frameless Native Windows 11 Titlebar (Drag + Caption Controls) */}
      <header
        className="topbar"
        onDoubleClick={(e) => {
          const target = e.target as HTMLElement | null;
          if (target?.closest('.topbar-nodrag, button, input, a, select')) return;
          void api.windowToggleMaximise().then(setIsMaximised).catch(() => {});
        }}
      >
        <div className="topbar-left topbar-nodrag">
          <button
            type="button"
            className="btn-icon"
            title={sidebarHidden ? t('展开侧边栏') : t('收起侧边栏')}
            onClick={() => setSidebarHidden((v) => !v)}
          >
            <PanelLeft size={15} />
          </button>
          <span className="topbar-brand-badge" aria-hidden="true">U</span>
          <span style={{ fontSize: 12.5, fontWeight: 700, color: 'var(--ink)', letterSpacing: '-0.01em' }}>UniMail</span>
          <span style={{ fontSize: 11, color: 'var(--ink-3)', marginLeft: 4 }}>· {navTitle}</span>
        </div>

        <div className="topbar-right topbar-nodrag">
          <button type="button" className="btn-icon" title={t('立即同步全部邮箱 (Ctrl+R)')} onClick={() => void handleSyncAll()} disabled={syncing}>
            <RefreshCw size={15} className={syncing ? 'spin' : ''} />
          </button>
          <button type="button" className="btn-icon" title={t('撰写新邮件 (Ctrl+N)')} onClick={() => openComposeNew()}>
            <PenSquare size={15} />
          </button>
          <button type="button" className="btn-icon" title={t('命令面板 (Ctrl+K)')} onClick={() => setShowPalette(true)}>
            <Command size={15} />
          </button>
          <button type="button" className="btn-icon" title={t('键盘快捷键 (?)')} onClick={() => setShowShortcuts(true)}>
            <Keyboard size={15} />
          </button>
          <button type="button" className="btn-icon" title={t('添加邮箱账号')} onClick={() => setShowAddAccount(true)}>
            <Plus size={15} />
          </button>
          <button
            type="button"
            className="btn-icon"
            title={isDark ? t('切换浅色模式') : t('切换深色模式')}
            onClick={() => void updatePrefs({ appearance: isDark ? 'light' : 'dark' })}
          >
            {isDark ? <Sun size={15} /> : <Moon size={15} />}
          </button>

          {/* 1-Click Quick Language Switcher Dropdown */}
          <div ref={langMenuRef} style={{ position: 'relative' }}>
            <button
              type="button"
              className="btn-icon"
              style={showLangMenu ? { background: 'var(--accent-soft)', color: 'var(--accent)' } : undefined}
              title={t('切换语言')}
              onClick={() => setShowLangMenu((v) => !v)}
            >
              <Globe size={15} />
            </button>
            {showLangMenu && (
              <div className="lang-dropdown-menu">
                <div style={{ fontSize: 11, fontWeight: 600, color: 'var(--ink-3)', padding: '4px 8px 3px' }}>
                  {t('界面语言')}
                </div>
                {langDropdownOptions.map((opt) => {
                  const active = langPref === opt.id;
                  return (
                    <button
                      key={opt.id}
                      type="button"
                      className={`sidebar-item ${active ? 'active' : ''}`}
                      style={{ padding: '6px 8px', fontSize: 12.5 }}
                      onClick={() => void handleSwitchLanguage(opt.id)}
                    >
                      <span className="sidebar-item-left" style={{ gap: 6 }}>
                        <span>{opt.label}</span>
                        {opt.hint && <span style={{ fontSize: 10.5, color: 'var(--ink-3)' }}>({opt.hint})</span>}
                      </span>
                      {active && <Check size={13} />}
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          <button
            type="button"
            className="btn-icon"
            title={t('外观与系统偏好设置')}
            onClick={() => setNav({ kind: 'tool', tool: 'themes' })}
          >
            <SlidersHorizontal size={15} />
          </button>
          {boot.preferences.privacyPinHash && (
            <button type="button" className="btn-icon" title={t('立即锁定')} onClick={() => setLocked(true)}>
              <Lock size={14} />
            </button>
          )}

          {/* Native Windows 11 Caption Controls (Minimize / Maximize / Close) */}
          <div className="win-caption-group">
            <button
              type="button"
              className="win-caption-btn"
              title={tr('最小化', 'Minimize', '最小化')}
              onClick={() => void api.windowMinimise().catch(() => {})}
            >
              <Minus size={13} />
            </button>
            <button
              type="button"
              className="win-caption-btn"
              title={isMaximised ? tr('向下还原', 'Restore', '元に戻す') : tr('最大化', 'Maximize', '最大化')}
              onClick={() => void api.windowToggleMaximise().then(setIsMaximised).catch(() => {})}
            >
              {isMaximised ? <RestoreIcon size={11.5} /> : <Square size={11.5} />}
            </button>
            <button
              type="button"
              className="win-caption-btn close"
              title={boot.preferences.closeToTray ? tr('最小化到托盘', 'Close to Tray', 'トレイに格納') : t('关闭')}
              onClick={() => void api.windowClose().catch(() => {})}
            >
              <X size={14} />
            </button>
          </div>
        </div>
      </header>

      {/* Auto-Update Banner (Live Progress Bar -> 1-Click Restart to Update) */}
      {updateResult?.hasUpdate && updateResult.release && (() => {
        const isReady = Boolean(updateResult.readyToRestart);
        const prog = !isReady ? updateProgress : null;
        const pct = prog ? Math.min(100, Math.max(0, prog.percent || 0)) : 0;
        const isStaging = Boolean(prog && (prog.stage === 'downloading' || prog.stage === 'verifying' || prog.stage === 'extracting'));
        const fmtMB = (b: number) => (b / (1024 * 1024)).toFixed(1);
        const progressLabel = prog
          ? prog.stage === 'verifying'
            ? tr(`正在校验 SHA-256… ${pct}%`, `Verifying SHA-256… ${pct}%`, `SHA-256 検証中… ${pct}%`)
            : prog.stage === 'extracting'
              ? tr(`正在解压更新包… ${pct}%`, `Preparing update package… ${pct}%`, `更新パッケージ展開中… ${pct}%`)
              : prog.totalBytes > 0
                ? `${pct}% (${fmtMB(prog.bytesDownloaded)} / ${fmtMB(prog.totalBytes)} MB)`
                : `${pct}%`
          : '';
        return (
          <div
            style={{
              background: isReady ? 'rgba(22, 163, 74, 0.12)' : 'var(--accent-soft)',
              borderBottom: '1px solid var(--hairline)',
              fontSize: 12.5,
            }}
          >
            <div
              style={{
                padding: '7px 16px',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'space-between',
                gap: 12,
              }}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: 9, minWidth: 0, flex: 1 }}>
                <ArrowDownCircle size={15} style={{ color: isReady ? '#16a34a' : 'var(--accent)', flexShrink: 0 }} />
                <strong style={{ flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>
                  {isReady
                    ? tr(
                        `UniMail v${updateResult.release.version} 已下载就绪，重启即可生效`,
                        `UniMail v${updateResult.release.version} ready — restart to update`,
                        `UniMail v${updateResult.release.version} 準備完了（再起動で更新）`,
                      )
                    : isStaging
                      ? tr(
                          `正在下载 UniMail v${updateResult.release.version} · ${progressLabel}`,
                          `Downloading UniMail v${updateResult.release.version} · ${progressLabel}`,
                          `UniMail v${updateResult.release.version} をダウンロード中 · ${progressLabel}`,
                        )
                      : tr(
                          `发现新版本 UniMail v${updateResult.release.version}（准备下载…）`,
                          `New version UniMail v${updateResult.release.version} available`,
                          `新バージョン UniMail v${updateResult.release.version} が利用可能`,
                        )}
                </strong>
                {isStaging ? (
                  <div
                    style={{
                      width: 130,
                      height: 6,
                      borderRadius: 99,
                      background: 'rgba(128,128,138,0.2)',
                      overflow: 'hidden',
                      flexShrink: 0,
                    }}
                  >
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
                ) : (
                  updateResult.release.notes && (
                    <span style={{ color: 'var(--ink-2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {updateResult.release.notes}
                    </span>
                  )
                )}
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexShrink: 0 }}>
                <button
                  type="button"
                  className="btn btn-primary"
                  style={{
                    padding: '3px 12px',
                    fontSize: 12,
                    fontVariantNumeric: 'tabular-nums',
                    background: isReady ? '#16a34a' : undefined,
                  }}
                  disabled={downloadingUpdate || isStaging}
                  onClick={async () => {
                    setDownloadingUpdate(true);
                    showToast(
                      isReady
                        ? tr('正在静默更新并自动重启 UniMail…', 'Applying update & restarting UniMail…', '更新を適用して再起動中…')
                        : t('正在后台下载更新包并校验 SHA-256…'),
                    );
                    try {
                      if (isReady) {
                        await api.applyStagedUpdateAndRestart();
                      } else {
                        await api.downloadAndInstallUpdate(updateResult.release!.downloadUrl, updateResult.release!.sha256 ?? '');
                      }
                      showToast(tr('正在自动重启以完成更新…', 'Restarting UniMail to finish update…', '再起動して更新を完了します…'));
                    } catch (e) {
                      showToast(tr(`自动更新失败：${String(e)}`, `Auto-update failed: ${String(e)}`, `自動アップデート失敗：${String(e)}`));
                    } finally {
                      setDownloadingUpdate(false);
                    }
                  }}
                >
                  {downloadingUpdate
                    ? tr('正在重启更新…', 'Restarting…', '再起動中…')
                    : isStaging
                      ? `${pct}%`
                      : isReady
                        ? tr('立即重启更新', 'Restart to Update', '再起動して更新')
                        : tr('更新并重启', 'Update & Restart', '更新して再起動')}
                </button>
                <button type="button" className="btn-icon" style={{ width: 22, height: 22 }} onClick={() => setUpdateResult(null)} title={t('稍后提醒')}>
                  <X size={13} />
                </button>
              </div>
            </div>
            {isStaging && (
              <div style={{ height: 2.5, width: '100%', background: 'rgba(128,128,138,0.14)' }}>
                <div
                  style={{
                    height: '100%',
                    width: `${Math.max(2, pct)}%`,
                    background: 'var(--accent)',
                    transition: 'width 0.14s ease-out',
                  }}
                />
              </div>
            )}
          </div>
        );
      })()}

      {/* Main Drag-Resizable 3-Pane / Inline Tool Workspace */}
      <main className="workspace-body">
        {!focusMode && !sidebarHidden && (
          <>
            <Sidebar
              width={sidebarWidth}
              accounts={boot.accounts}
              folders={boot.folders}
              nav={nav}
              unreadInboxCount={unreadInboxCount}
              starredCount={starredCount}
              todoCount={todoCount}
              attachmentCount={attachmentCount}
              templateCount={templates.length}
              syncing={syncing}
              syncStatusByAccount={syncStatusByAccount}
              autoSyncMinutes={boot.preferences.autoSyncInterval}
              onSelectNav={handleSelectNav}
              onAddAccount={handleOpenAddAccount}
              onEditAccount={openEditAccount}
              onSyncAll={handleSyncAll}
              onSyncAccount={handleSyncAccount}
              onCreateFolder={handleCreateFolder}
              onRenameFolder={handleRenameFolder}
              onDeleteFolder={handleDeleteFolder}
              onMarkAllRead={handleMarkAllRead}
              onEmptyTrash={handleEmptyTrash}
              onDropMessage={handleDropMessage}
              onExitDemo={handleExitDemo}
              onLoadDemo={handleLoadDemo}
            />
            <div
              className={`pane-resizer ${draggingPane === 'sidebar' ? 'dragging' : ''}`}
              onMouseDown={(e) => startResize('sidebar', e)}
              role="separator"
              aria-orientation="vertical"
            />
          </>
        )}

        {nav.kind === 'tool' ? (
          <section className="detail-pane">
            <Suspense fallback={<div style={{ padding: 24, color: 'var(--ink-3)', fontSize: 13 }}>{t('加载中…')}</div>}>
            <WorkspaceTools
              tool={nav.tool}
              appVersion={boot.version}
              accounts={boot.accounts}
              prefs={boot.preferences}
              mcpInfo={boot.mcp}
              updateResult={updateResult}
              updateProgress={updateProgress}
              onUpdatePrefs={updatePrefs}
              onSwitchLanguage={handleSwitchLanguage}
              onComposeWith={openComposeNew}
              onToast={showToast}
              onUpdateNotice={setUpdateNoticeDialog}
              onRefreshMail={handleRefreshMail}
            />
            </Suspense>
          </section>
        ) : (
          <>
            {!focusMode && (
              <>
                <MessageList
                  width={listWidth}
                  title={navTitle}
                  messages={messages}
                  accounts={boot.accounts}
                  folders={boot.folders}
                  selectedId={selectedId}
                  multiMode={multiMode}
                  checkedIds={checkedIds}
                  selectionAnchorId={selectionAnchorId}
                  visibleIdsRef={visibleIdsRef}
                  searchText={searchText}
                  filter={filter}
                  accountFilterId={accountFilterId}
                  prefs={boot.preferences}
                  isTrashView={nav.kind === 'mailbox' && nav.view === 'trash'}
                  canLoadOlder={
                    nav.kind === 'folder' &&
                    !boot.accounts.find((a) => a.id === nav.accountId)?.isDemo
                  }
                  loadingOlder={loadingOlder}
                  onSearchChange={setSearchText}
                  onFilterChange={setFilter}
                  onAccountFilterChange={setAccountFilterId}
                  onSelectMessage={handleSelectMessage}
                  onSelectionChange={handleSelectionChange}
                  onOpenStandalone={handleOpenStandalone}
                  onResumeDraft={handleResumeDraft}
                  onReply={openReply}
                  onForward={openForward}
                  onToggleRead={handleToggleRead}
                  onToggleStar={handleToggleStar}
                  onArchive={handleArchive}
                  onDelete={handleDelete}
                  onMoveMessage={handleMoveMessage}
                  onBatchAction={handleBatchAction}
                  onEmptyTrash={handleEmptyAllTrash}
                  onLoadOlder={handleLoadOlder}
                  onCopyHighlight={handleCopyHighlight}
                  onUpdatePrefs={updatePrefs}
                />
                <div
                  className={`pane-resizer ${draggingPane === 'list' ? 'dragging' : ''}`}
                  onMouseDown={(e) => startResize('list', e)}
                  role="separator"
                  aria-orientation="vertical"
                />
              </>
            )}

            <MessageDetail
              detail={detail}
              loadingDetail={loadingDetail}
              previewHeader={previewHeader}
              account={detailAccount}
              isDark={isDark}
              focusMode={focusMode}
              onToggleFocus={handleToggleFocus}
              onReply={openReply}
              onForward={openForward}
              onResumeDraft={handleResumeDraft}
              onArchive={handleArchive}
              onDelete={handleDelete}
              onToggleStar={handleToggleStar}
              onToggleRead={handleToggleRead}
              onOpenStandalone={handleOpenStandalone}
              onCopyHighlight={handleCopyHighlight}
              onSaveAttachment={handleSaveAttachment}
              onSaveAllAttachments={handleSaveAllAttachments}
              onExportEML={handleExportEML}
              onLoadRemoteImages={handleLoadRemoteImages}
              onQuickReplySend={handleQuickReplySend}
              onUpdateMeta={handleUpdateMeta}
              onJumpToMessage={handleJumpToMessage}
            />
          </>
        )}
      </main>

      {/* Manual Check-for-Updates Result Dialog (Up-to-Date / Error) */}
      {updateNoticeDialog && (
        <div className="modal-backdrop" onClick={() => setUpdateNoticeDialog(null)}>
          <div
            className="modal-window"
            style={{ width: 'min(390px, 90vw)', padding: '22px 24px 18px', textAlign: 'center' }}
            onClick={(e) => e.stopPropagation()}
          >
            <div style={{ display: 'flex', justifyContent: 'center', marginBottom: 12 }}>
              {updateNoticeDialog.isError ? (
                <div style={{ width: 44, height: 44, borderRadius: '50%', background: 'rgba(245,158,11,0.14)', color: '#d97706', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <AlertCircle size={24} />
                </div>
              ) : (
                <div style={{ width: 44, height: 44, borderRadius: '50%', background: 'rgba(16,185,129,0.14)', color: '#10b981', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <CheckCircle2 size={24} />
                </div>
              )}
            </div>
            <div style={{ fontSize: 15.5, fontWeight: 700, marginBottom: 8 }}>{updateNoticeDialog.title}</div>
            <div style={{ fontSize: 13, color: 'var(--ink-2)', lineHeight: 1.6, marginBottom: 18 }}>
              {updateNoticeDialog.body}
            </div>
            <div style={{ display: 'flex', justifyContent: 'center' }}>
              <button
                type="button"
                className="btn btn-primary"
                style={{ minWidth: 96, justifyContent: 'center' }}
                autoFocus
                onClick={() => setUpdateNoticeDialog(null)}
              >
                {tr('好', 'OK', 'OK')}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Keyboard Shortcut Cheat-Sheet Modal (?) */}
      {showShortcuts && (
        <div className="modal-backdrop" onClick={() => setShowShortcuts(false)}>
          <div className="modal-window" style={{ width: 'min(640px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
              <strong style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
                <Keyboard size={15} style={{ color: 'var(--accent)' }} /> {t('键盘快捷键速查')}
              </strong>
              <button type="button" className="btn-icon" onClick={() => setShowShortcuts(false)} title={t('关闭 (Esc)')}>
                <X size={15} />
              </button>
            </div>
            <div style={{ padding: 20, display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 20, overflowY: 'auto' }}>
              <div>
                <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', marginBottom: 10, textTransform: 'uppercase' }}>
                  {t('单键高效操作')}
                </div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                  {[
                    ['j / k', t('下一封 / 上一封邮件')],
                    ['c', t('撰写新邮件 (单键)')],
                    ['r / a / f', t('回复 / 全部回复 / 转发')],
                    ['e', t('归档当前邮件')],
                    ['s', t('切换星标')],
                    ['u', t('切换已读 / 未读')],
                    ['/', t('聚焦搜索框')],
                    ['?', t('显示或关闭此快捷键指南')],
                    ['Esc', t('关闭弹窗或清除搜索')],
                  ].map(([k, desc]) => (
                    <div key={k} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, fontSize: 12.5 }}>
                      <span style={{ color: 'var(--ink-2)' }}>{desc}</span>
                      <span className="kbd-badge">{k}</span>
                    </div>
                  ))}
                </div>
              </div>
              <div>
                <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', marginBottom: 10, textTransform: 'uppercase' }}>
                  {t('组合快捷键')}
                </div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                  {[
                    ['Ctrl+A', tr('全选当前列表邮件', 'Select all visible emails', '一覧のメールを全選択')],
                    ['Shift+Click / ↑↓', tr('连续区间多选邮件', 'Range multi-select emails', '範囲複数選択')],
                    ['Ctrl+Click', tr('自由点选 / 取消勾选', 'Toggle multi-select item', '個別複数選択')],
                    ['Ctrl+K', t('呼出全局命令面板')],
                    ['Ctrl+N', t('撰写新邮件')],
                    ['Ctrl+F', t('聚焦搜索框')],
                    ['Ctrl+Alt+F', t('当前邮件正文内查找')],
                    ['Ctrl+R', t('立即同步全部邮箱')],
                    ['Ctrl+E', t('归档当前 / 已选邮件')],
                    ['Ctrl+Z', t('撤销删除 / 归档')],
                    ['Ctrl+Shift+O', t('在独立窗口打开邮件')],
                    ['Del', tr('删除当前 / 批量删除已选邮件', 'Delete selected email(s)', '選択メールを削除')],
                  ].map(([k, desc]) => (
                    <div key={k} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, fontSize: 12.5 }}>
                      <span style={{ color: 'var(--ink-2)' }}>{desc}</span>
                      <span className="kbd-badge">{k}</span>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Account Edit / Signature / Delete Modal */}
      {editingAccount && (
        <div className="modal-backdrop" onClick={() => setEditingAccount(null)}>
          <div className="modal-window" style={{ width: 'min(480px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
              <strong>
                {tr(`管理账号 · ${editingAccount.emailAddress}`, `Manage Account · ${editingAccount.emailAddress}`, `アカウント管理 · ${editingAccount.emailAddress}`)}
              </strong>
              <button type="button" className="btn-icon" onClick={() => setEditingAccount(null)}><X size={15} /></button>
            </div>
            <div style={{ padding: 18, display: 'flex', flexDirection: 'column', gap: 12 }}>
              <div>
                <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>{t('账号显示名称')}</label>
                <input className="input-field" value={editName} onChange={(e) => setEditName(e.target.value)} />
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                <span style={{ fontSize: 12, color: 'var(--ink-2)' }}>{t('账号色标：')}</span>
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
                <label style={{ fontSize: 12, color: 'var(--ink-2)', display: 'block', marginBottom: 4 }}>{t('发件默认签名')}</label>
                <textarea className="input-field" rows={3} placeholder={t('例如：Best regards, Alex')} value={editSig} onChange={(e) => setEditSig(e.target.value)} />
              </div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: 6 }}>
                <button
                  type="button"
                  className="btn btn-danger"
                  onClick={async () => {
                    detailCacheRef.current.clear();
                    await api.deleteAccount(editingAccount.id);
                    const removedEmail = editingAccount.emailAddress;
                    setEditingAccount(null);
                    await refreshBootstrap();
                    await refreshMessages();
                    showToast(tr(`已移除账号 ${removedEmail}`, `Removed account ${removedEmail}`, `アカウント ${removedEmail} を削除しました`));
                  }}
                >
                  <Trash2 size={13} /> {t('移除此账号')}
                </button>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="btn" onClick={() => setEditingAccount(null)}>{t('取消')}</button>
                  <button
                    type="button"
                    className="btn btn-primary"
                    onClick={async () => {
                      await api.updateAccountMeta(editingAccount.id, editName, editColor, editSig);
                      setEditingAccount(null);
                      await refreshBootstrap();
                      showToast(t('已保存账号设置'));
                    }}
                  >
                    {t('保存')}
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}

      {composeInit && (
        <Suspense fallback={null}>
        <ComposeModal
          key={composeKey}
          init={composeInit}
          accounts={boot.accounts}
          templates={templates}
          contacts={contacts}
          undoSendDelay={boot.preferences.undoSendDelay ?? 5}
          onClose={() => setComposeInit(null)}
          onSent={(m) => {
            showToast(m);
            void refreshMessages();
            void refreshBootstrap();
          }}
          onQueueSend={(req, reopen) => queueUndoableSend(req, reopen)}
        />
        </Suspense>
      )}

      {showAddAccount && (
        <Suspense fallback={null}>
        <AddAccountModal
          providers={boot.providers}
          onClose={() => setShowAddAccount(false)}
          onSaved={async (acc) => {
            await refreshBootstrap();
            await refreshMessages();
            showToast(
              tr(
                `已添加账号 ${acc.emailAddress}，正在后台同步`,
                `Added ${acc.emailAddress} — syncing in background`,
                `${acc.emailAddress} を追加しました（バックグラウンドで同期中）`,
              ),
            );
          }}
        />
        </Suspense>
      )}

      {showPalette && (
        <Suspense fallback={null}>
        <CommandPalette
          messages={messages}
          onClose={() => setShowPalette(false)}
          onCompose={() => openComposeNew()}
          onSyncAll={() => void handleSyncAll()}
          onSelectNav={(target) => setNav(target)}
          onSelectMessage={(m) => {
            if (nav.kind === 'tool') {
              setNav({ kind: 'mailbox', view: 'unifiedInbox' });
            }
            selectMessageByUser(m.id);
          }}
          onSwitchTheme={(id: VisualVibeId) => {
            void updatePrefs({ visualVibe: id });
            showToast(t('已切换主题'));
          }}
          onSwitchLanguage={(l: AppLanguagePref) => void handleSwitchLanguage(l)}
          onShowShortcuts={() => setShowShortcuts(true)}
        />
        </Suspense>
      )}

      {standaloneId && (
        <Suspense fallback={null}>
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
        </Suspense>
      )}

      {pendingSend && (
        <div className="undo-send-pill">
          <Send size={13} style={{ color: '#4fa8ff' }} />
          <span>
            {tr(
              `邮件将在 ${pendingSend.secondsLeft} 秒后发送…`,
              `Sending email in ${pendingSend.secondsLeft}s…`,
              `${pendingSend.secondsLeft} 秒後に送信します…`,
            )}
          </span>
          <button
            type="button"
            className="undo-send-btn primary"
            onClick={cancelPendingSend}
          >
            <Undo2 size={12} /> {tr('撤销发送', 'Undo Send', '送信取消')}
          </button>
          <button
            type="button"
            className="undo-send-btn"
            onClick={() => void flushPendingSend(pendingSend.req)}
          >
            {tr('立即发送', 'Send Now', '今すぐ送信')}
          </button>
        </div>
      )}

      {toast && !pendingSend && (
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
              <Undo2 size={12} /> {t('撤销')}
            </button>
          )}
        </div>
      )}
    </div>
  );
};
