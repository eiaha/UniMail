import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Search, SlidersHorizontal, Star, Paperclip, MailOpen, Mail,
  ArrowUpDown, CheckSquare, CheckCheck, Archive, Trash2, Copy, Check, X,
  Reply, ReplyAll, Forward, ExternalLink, FolderInput, Filter,
  Edit3, RefreshCw,
} from 'lucide-react';
import {
  AppPreferences, MailAccount, MailFolder, MailMessage, SmartHighlight,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { useI18n } from '../i18n';
import { ContextMenu, ContextMenuItem } from './ContextMenu';

interface MessageListProps {
  width?: number;
  title: string;
  messages: MailMessage[];
  accounts: MailAccount[];
  folders: MailFolder[];
  selectedId: string | null;
  multiMode: boolean;
  checkedIds: string[];
  selectionAnchorId: string | null;
  visibleIdsRef: React.MutableRefObject<string[]>;
  searchText: string;
  filter: 'all' | 'unread' | 'starred' | 'attachments';
  accountFilterId: string;
  prefs: AppPreferences;
  isTrashView?: boolean;
  canLoadOlder?: boolean;
  loadingOlder?: boolean;
  onSearchChange: (v: string) => void;
  onFilterChange: (f: 'all' | 'unread' | 'starred' | 'attachments') => void;
  onAccountFilterChange: (id: string) => void;
  onSelectMessage: (msg: MailMessage) => void;
  onSelectionChange: (next: { multiMode: boolean; checkedIds: string[]; anchorId?: string | null; selectedId?: string | null }) => void;
  onOpenStandalone: (msg: MailMessage) => void;
  onResumeDraft: (msg: MailMessage) => void;
  onReply: (msg: MailMessage, replyAll: boolean) => void;
  onForward: (msg: MailMessage) => void;
  onToggleRead: (msg: MailMessage) => void;
  onToggleStar: (msg: MailMessage) => void;
  onArchive: (msg: MailMessage) => void;
  onDelete: (msg: MailMessage) => void;
  onMoveMessage: (msg: MailMessage, folderId: string, role: string) => void;
  onBatchAction: (ids: string[], action: 'read' | 'unread' | 'star' | 'archive' | 'delete') => void;
  onEmptyTrash: () => void;
  onLoadOlder: () => void;
  onCopyHighlight: (val: string, label: string) => void;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
}

function shortAccountTag(acc?: MailAccount): string {
  if (!acc) return '';
  switch (acc.providerId) {
    case 'qq': return 'QQ';
    case 'netease-163': return '163';
    case 'netease-126': return '126';
    case 'aliyun-enterprise': return 'Ali';
    case 'tencent-exmail': return 'Exmail';
    case 'icloud': return 'iCloud';
    case 'gmail': return 'Gmail';
    case 'outlook': return 'Outlook';
    case 'feishu': return 'Feishu';
    default: return acc.displayName.slice(0, 6);
  }
}

function normalizeThreadSubj(s: string): string {
  return s.toLowerCase().replace(/^((re|fw|fwd|回复|转发)\s*[:：]\s*)+/i, '').trim();
}

interface RowHandlers {
  onClick: (msg: MailMessage, e: React.MouseEvent) => void;
  onDoubleClick: (msg: MailMessage, e: React.MouseEvent) => void;
  onContextMenu: (msg: MailMessage, e: React.MouseEvent) => void;
  onToggleCheck: (id: string, shiftKey: boolean) => void;
  onResumeDraft: (msg: MailMessage) => void;
  onToggleRead: (msg: MailMessage) => void;
  onToggleStar: (msg: MailMessage) => void;
  onArchive: (msg: MailMessage) => void;
  onDelete: (msg: MailMessage) => void;
  onCopyHighlight: (hl: SmartHighlight, e: React.MouseEvent) => void;
}

interface MessageRowProps {
  msg: MailMessage;
  accColor: string;
  accTag: string;
  isChecked: boolean;
  isSelected: boolean;
  multiMode: boolean;
  density: AppPreferences['listDensity'];
  titleFirst: AppPreferences['listTitleFirst'];
  showAvatars: boolean;
  showAccountBadges: boolean;
  previewLines: number;
  showHighlights: boolean;
  timeLabel: string;
  copiedHighlightId: string | null;
  draftBadgeLabel: string;
  editDraftLabel: string;
  markUnreadLabel: string;
  markReadLabel: string;
  unstarLabel: string;
  starLabel: string;
  archiveLabel: string;
  deleteLabel: string;
  copiedLabel: string;
  unknownSenderLabel: string;
  handlersRef: React.MutableRefObject<RowHandlers>;
}

const MessageRow: React.FC<MessageRowProps> = React.memo(({
  msg,
  accColor,
  accTag,
  isChecked,
  isSelected,
  multiMode,
  density,
  titleFirst,
  showAvatars,
  showAccountBadges,
  previewLines,
  showHighlights,
  timeLabel,
  copiedHighlightId,
  draftBadgeLabel,
  editDraftLabel,
  markUnreadLabel,
  markReadLabel,
  unstarLabel,
  starLabel,
  archiveLabel,
  deleteLabel,
  copiedLabel,
  unknownSenderLabel,
  handlersRef,
}) => {
  const senderName = msg.from.name || msg.from.address || unknownSenderLabel;
  const primaryLine = titleFirst === 'subject' ? msg.subject : senderName;
  const secondaryLine = titleFirst === 'subject' ? senderName : msg.subject;

  return (
    <div
      data-msg-id={msg.id}
      draggable
      onDragStart={(e) => {
        e.dataTransfer.setData('text/unimail-message-id', msg.id);
        e.dataTransfer.effectAllowed = 'move';
      }}
      className={`msg-row density-${density} ${!msg.isRead ? 'unread' : ''}`}
      style={
        isSelected
          ? {
              background: `${accColor}1c`,
              borderColor: `${accColor}48`,
            }
          : undefined
      }
      onClick={(e) => handlersRef.current.onClick(msg, e)}
      onDoubleClick={(e) => handlersRef.current.onDoubleClick(msg, e)}
      onContextMenu={(e) => handlersRef.current.onContextMenu(msg, e)}
    >
      {!multiMode && (
        <div className="msg-row-quick-actions" onClick={(e) => e.stopPropagation()}>
          {msg.folderRole === 'drafts' && (
            <button
              type="button"
              className="msg-row-quick-btn"
              title={editDraftLabel}
              onClick={() => handlersRef.current.onResumeDraft(msg)}
            >
              <Edit3 size={12} />
            </button>
          )}
          <button
            type="button"
            className="msg-row-quick-btn"
            title={msg.isRead ? markUnreadLabel : markReadLabel}
            onClick={() => handlersRef.current.onToggleRead(msg)}
          >
            {msg.isRead ? <Mail size={12} /> : <MailOpen size={12} />}
          </button>
          <button
            type="button"
            className="msg-row-quick-btn"
            title={msg.isStarred ? unstarLabel : starLabel}
            onClick={() => handlersRef.current.onToggleStar(msg)}
          >
            <Star
              size={12}
              fill={msg.isStarred ? '#f59e0b' : 'none'}
              color={msg.isStarred ? '#f59e0b' : 'currentColor'}
            />
          </button>
          <button
            type="button"
            className="msg-row-quick-btn"
            title={archiveLabel}
            onClick={() => handlersRef.current.onArchive(msg)}
          >
            <Archive size={12} />
          </button>
          <button
            type="button"
            className="msg-row-quick-btn danger"
            title={deleteLabel}
            onClick={() => handlersRef.current.onDelete(msg)}
          >
            <Trash2 size={12} />
          </button>
        </div>
      )}

      <div className="msg-gutter">
        {multiMode ? (
          <input
            type="checkbox"
            checked={isChecked}
            onChange={() => {}}
            onClick={(e) => {
              e.stopPropagation();
              handlersRef.current.onToggleCheck(msg.id, e.shiftKey);
            }}
          />
        ) : (
          <>
            <button
              type="button"
              className={`gutter-btn ${!msg.isRead ? 'visible' : ''}`}
              title={msg.isRead ? markUnreadLabel : markReadLabel}
              onClick={(e) => {
                e.stopPropagation();
                handlersRef.current.onToggleRead(msg);
              }}
            >
              {!msg.isRead ? (
                <span className="unread-dot" style={{ background: accColor }} />
              ) : (
                <MailOpen size={11} style={{ color: 'var(--ink-3)' }} />
              )}
            </button>
            <button
              type="button"
              className={`gutter-btn ${msg.isStarred ? 'visible' : ''}`}
              title={msg.isStarred ? unstarLabel : starLabel}
              onClick={(e) => {
                e.stopPropagation();
                handlersRef.current.onToggleStar(msg);
              }}
            >
              <Star
                size={12}
                fill={msg.isStarred ? '#f59e0b' : 'none'}
                color={msg.isStarred ? '#f59e0b' : 'var(--ink-3)'}
              />
            </button>
          </>
        )}
      </div>

      {showAvatars && (
        <div
          className="avatar-circle"
          style={{ width: 28, height: 28, fontSize: 11, background: `${accColor}1f`, color: accColor, marginTop: 2 }}
        >
          {senderName.slice(0, 1).toUpperCase()}
        </div>
      )}

      <div className="msg-body-col">
        <div className="msg-top-line">
          <span className="msg-sender">
            {msg.folderRole === 'drafts' && (
              <span style={{ color: '#e5484d', fontSize: 11, fontWeight: 700, marginRight: 5 }}>
                [{draftBadgeLabel}]
              </span>
            )}
            {primaryLine}
          </span>
          <div style={{ display: 'flex', alignItems: 'center', gap: 4, flexShrink: 0 }}>
            {msg.hasAttachments && <Paperclip size={11} style={{ color: 'var(--ink-3)' }} />}
            <span className="msg-time" style={!msg.isRead ? { color: accColor, fontWeight: 600 } : undefined}>
              {timeLabel}
            </span>
          </div>
        </div>

        <div className="msg-subject-line">
          <span className="msg-subject">{secondaryLine}</span>
          {showAccountBadges && accTag && (
            <span className="msg-provider-mini">
              <span style={{ width: 4.5, height: 4.5, borderRadius: '50%', background: accColor, opacity: 0.85 }} />
              <span>{accTag}</span>
            </span>
          )}
        </div>

        {previewLines > 0 && msg.snippet && (
          <div className="msg-snippet" style={{ WebkitLineClamp: previewLines }}>
            {msg.snippet}
          </div>
        )}

        {showHighlights && msg.highlights && msg.highlights.length > 0 && (
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 4 }}>
            {msg.highlights.slice(0, 1).map((hl) => {
              const isCopied = copiedHighlightId === hl.id;
              const cls = isCopied
                ? 'copied'
                : hl.kind === 'verificationCode'
                  ? 'otp'
                  : hl.kind === 'trackingNumber'
                    ? 'track'
                    : 'amount';
              return (
                <button
                  key={hl.id}
                  type="button"
                  className={`smart-pill ${cls}`}
                  style={{ padding: '1px 7px', fontSize: 10.5 }}
                  onClick={(e) => handlersRef.current.onCopyHighlight(hl, e)}
                >
                  {isCopied ? <Check size={9} /> : <Copy size={9} />}
                  <span>{isCopied ? copiedLabel : hl.label}</span>
                </button>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
});

const INITIAL_RENDER_WINDOW = 120;
const RENDER_WINDOW_STEP = 120;

export const MessageList: React.FC<MessageListProps> = React.memo(({
  width,
  title,
  messages,
  accounts,
  folders,
  selectedId,
  multiMode,
  checkedIds,
  selectionAnchorId,
  visibleIdsRef,
  searchText,
  filter,
  accountFilterId,
  prefs,
  isTrashView,
  canLoadOlder,
  loadingOlder,
  onSearchChange,
  onFilterChange,
  onAccountFilterChange,
  onSelectMessage,
  onSelectionChange,
  onOpenStandalone,
  onResumeDraft,
  onReply,
  onForward,
  onToggleRead,
  onToggleStar,
  onArchive,
  onDelete,
  onMoveMessage,
  onBatchAction,
  onEmptyTrash,
  onLoadOlder,
  onCopyHighlight,
  onUpdatePrefs,
}) => {
  const { t, tr, locale } = useI18n();
  const [showOptions, setShowOptions] = useState(false);
  const [ascending, setAscending] = useState(false);
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const [searchFocused, setSearchFocused] = useState(false);
  const [ctxMenu, setCtxMenu] = useState<{ x: number; y: number; items: ContextMenuItem[] } | null>(null);
  const [renderLimit, setRenderLimit] = useState(INITIAL_RENDER_WINDOW);
  const listScrollRef = useRef<HTMLDivElement>(null);

  // Reset progressive render window when switching mailbox/filter/search so initial paint is instant
  useEffect(() => {
    setRenderLimit(INITIAL_RENDER_WINDOW);
  }, [title, filter, searchText, accountFilterId, ascending]);

  // Clear visibleIdsRef on unmount (e.g. Focus Mode) so keyboard navigation never references stale IDs
  useEffect(() => {
    return () => {
      visibleIdsRef.current = [];
    };
  }, [visibleIdsRef]);

  // Auto-scroll active message row into view on keyboard ↑/↓, j/k, Shift+↑/↓ navigation
  useEffect(() => {
    if (!selectedId || !listScrollRef.current) return;
    const escaped =
      typeof CSS !== 'undefined' && typeof CSS.escape === 'function'
        ? CSS.escape(selectedId)
        : selectedId.replace(/["\\]/g, '\\$&');
    const el = listScrollRef.current.querySelector<HTMLElement>(`[data-msg-id="${escaped}"]`);
    if (el) {
      el.scrollIntoView({ block: 'nearest' });
    }
  }, [selectedId, renderLimit]);

  const accountMap = useMemo(() => {
    const m: Record<string, MailAccount> = {};
    accounts.forEach((a) => (m[a.id] = a));
    return m;
  }, [accounts]);

  const checkedSet = useMemo(() => new Set(checkedIds), [checkedIds]);

  const timeFormatter = useMemo(
    () => new Intl.DateTimeFormat(locale, { hour: '2-digit', minute: '2-digit', hour12: false }),
    [locale],
  );
  const dateFormatter = useMemo(
    () => new Intl.DateTimeFormat(locale, { month: 'numeric', day: 'numeric' }),
    [locale],
  );

  // Compute day boundary references once per render instead of allocating 800 Date objects
  const nowDate = new Date();
  const nowMs = nowDate.getTime();
  const todayStr = nowDate.toDateString();
  const yestDate = new Date(nowMs - 86400000);
  const yestStr = yestDate.toDateString();
  const yestLabel = t('昨天');
  const todayLabel = t('今天');
  const weekLabel = t('近 7 天');
  const earlierLabel = t('更早');

  const formatShortTime = (iso: string): string => {
    const d = new Date(iso);
    const ds = d.toDateString();
    if (ds === todayStr) return timeFormatter.format(d);
    if (ds === yestStr) return `${yestLabel} ${timeFormatter.format(d)}`;
    return dateFormatter.format(d);
  };

  const dateBucket = (iso: string): string => {
    const d = new Date(iso);
    const ds = d.toDateString();
    if (ds === todayStr) return todayLabel;
    if (ds === yestStr) return yestLabel;
    const diffDays = (nowMs - d.getTime()) / 86400000;
    if (diffDays <= 7) return weekLabel;
    return earlierLabel;
  };

  const displayedMessages = useMemo(() => {
    let arr = messages;
    if (prefs.listConversationFold) {
      const seen = new Set<string>();
      arr = arr.filter((m) => {
        const key = normalizeThreadSubj(m.subject) || m.id;
        if (seen.has(key)) return false;
        seen.add(key);
        return true;
      });
    }
    return ascending ? [...arr].reverse() : arr;
  }, [messages, prefs.listConversationFold, ascending]);

  const grouped = useMemo(() => {
    if (!prefs.listDateGrouping) return [{ label: '', items: displayedMessages }];
    const map = new Map<string, MailMessage[]>();
    for (const m of displayedMessages) {
      const b = dateBucket(m.date);
      if (!map.has(b)) map.set(b, []);
      map.get(b)!.push(m);
    }
    return Array.from(map.entries()).map(([label, items]) => ({ label, items }));
  }, [displayedMessages, prefs.listDateGrouping, locale]);

  const unreadIds = useMemo(
    () => displayedMessages.filter((m) => !m.isRead).map((m) => m.id),
    [displayedMessages],
  );

  // Keep visual top-to-bottom order synced for Shift+Click & Shift+Arrow range selection
  const orderedIds = useMemo(() => grouped.flatMap((g) => g.items.map((m) => m.id)), [grouped]);
  visibleIdsRef.current = orderedIds;

  // Ensure keyboard selection beyond current progressive window expands immediately
  useEffect(() => {
    if (!selectedId) return;
    const idx = orderedIds.indexOf(selectedId);
    if (idx >= renderLimit) {
      setRenderLimit(idx + 40);
    }
  }, [selectedId, orderedIds, renderLimit]);

  // Slice grouped messages to progressive render window (120 rows at a time)
  const visibleGroups = useMemo(() => {
    if (displayedMessages.length <= renderLimit) return grouped;
    const out: Array<{ label: string; items: MailMessage[] }> = [];
    let remaining = renderLimit;
    for (const g of grouped) {
      if (remaining <= 0) break;
      if (g.items.length <= remaining) {
        out.push(g);
        remaining -= g.items.length;
      } else {
        out.push({ label: g.label, items: g.items.slice(0, remaining) });
        remaining = 0;
      }
    }
    return out;
  }, [grouped, displayedMessages.length, renderLimit]);

  const handleListScroll = (e: React.UIEvent<HTMLDivElement>) => {
    if (renderLimit >= displayedMessages.length) return;
    const el = e.currentTarget;
    if (el.scrollHeight - el.scrollTop - el.clientHeight < 360) {
      setRenderLimit((prev) => Math.min(displayedMessages.length, prev + RENDER_WINDOW_STEP));
    }
  };

  const hasActiveFilter = Boolean(searchText.trim() || filter !== 'all' || accountFilterId);

  const toggleCheck = (id: string, shiftKey = false) => {
    if (shiftKey) {
      const anchor = selectionAnchorId || selectedId || orderedIds[0];
      const aIdx = anchor ? orderedIds.indexOf(anchor) : -1;
      const bIdx = orderedIds.indexOf(id);
      if (aIdx >= 0 && bIdx >= 0) {
        const lo = Math.min(aIdx, bIdx);
        const hi = Math.max(aIdx, bIdx);
        const range = orderedIds.slice(lo, hi + 1);
        onSelectionChange({ multiMode: true, checkedIds: range, anchorId: anchor, selectedId: id });
        return;
      }
    }
    const next = checkedIds.includes(id) ? checkedIds.filter((x) => x !== id) : [...checkedIds, id];
    onSelectionChange({ multiMode: true, checkedIds: next, anchorId: id });
  };

  const handleRowClick = (msg: MailMessage, e: React.MouseEvent) => {
    if (e.shiftKey) {
      e.preventDefault();
      window.getSelection()?.removeAllRanges();
      const anchor = selectionAnchorId || selectedId || orderedIds[0];
      const aIdx = anchor ? orderedIds.indexOf(anchor) : -1;
      const bIdx = orderedIds.indexOf(msg.id);
      if (aIdx >= 0 && bIdx >= 0) {
        const lo = Math.min(aIdx, bIdx);
        const hi = Math.max(aIdx, bIdx);
        const range = orderedIds.slice(lo, hi + 1);
        const nextChecked =
          e.ctrlKey || e.metaKey
            ? Array.from(new Set([...checkedIds, ...range]))
            : range;
        onSelectionChange({ multiMode: true, checkedIds: nextChecked, anchorId: anchor, selectedId: msg.id });
      } else {
        onSelectionChange({ multiMode: true, checkedIds: [msg.id], anchorId: msg.id, selectedId: msg.id });
      }
      return;
    }

    if (e.ctrlKey || e.metaKey) {
      e.preventDefault();
      const base =
        !multiMode && selectedId && selectedId !== msg.id && checkedIds.length === 0
          ? [selectedId]
          : checkedIds;
      const exists = base.includes(msg.id);
      const next = exists ? base.filter((x) => x !== msg.id) : [...base, msg.id];
      onSelectionChange({
        multiMode: next.length > 0,
        checkedIds: next,
        anchorId: msg.id,
        selectedId: msg.id,
      });
      return;
    }

    if (multiMode) {
      toggleCheck(msg.id, false);
      return;
    }

    onSelectionChange({ multiMode: false, checkedIds: [], anchorId: msg.id });
    onSelectMessage(msg);
  };

  const runBatch = (act: 'read' | 'unread' | 'star' | 'archive' | 'delete') => {
    if (checkedIds.length === 0) return;
    onBatchAction(checkedIds, act);
    onSelectionChange({ multiMode: false, checkedIds: [] });
  };

  const handleCopy = (hl: SmartHighlight, e: React.MouseEvent) => {
    e.stopPropagation();
    onCopyHighlight(hl.copyValue, hl.label);
    setCopiedId(hl.id);
    setTimeout(() => setCopiedId((cur) => (cur === hl.id ? null : cur)), 1500);
  };

  const openRowContextMenu = (msg: MailMessage, e: React.MouseEvent) => {
    e.preventDefault();
    e.stopPropagation();

    // If right-clicking inside a multi-selection of 2+ emails, offer direct batch actions
    if (checkedIds.length > 1 && checkedIds.includes(msg.id)) {
      const cnt = checkedIds.length;
      const batchItems: ContextMenuItem[] = [
        {
          id: 'batch-read',
          label: tr(`将已选 ${cnt} 封标为已读`, `Mark ${cnt} Selected as Read`, `選択した ${cnt} 件を既読にする`),
          icon: <MailOpen size={13} />,
          onClick: () => runBatch('read'),
        },
        {
          id: 'batch-unread',
          label: tr(`将已选 ${cnt} 封标为未读`, `Mark ${cnt} Selected as Unread`, `選択した ${cnt} 件を未読にする`),
          icon: <Mail size={13} />,
          onClick: () => runBatch('unread'),
        },
        {
          id: 'batch-star',
          label: tr(`给已选 ${cnt} 封加星标`, `Star ${cnt} Selected`, `選択した ${cnt} 件にスター`),
          icon: <Star size={13} color="#f59e0b" />,
          shortcut: 'S',
          onClick: () => runBatch('star'),
        },
        {
          id: 'batch-archive',
          label: tr(`归档已选 ${cnt} 封邮件`, `Archive ${cnt} Selected`, `選択した ${cnt} 件をアーカイブ`),
          icon: <Archive size={13} />,
          shortcut: 'E',
          onClick: () => runBatch('archive'),
        },
        { id: 'batch-div', divider: true },
        {
          id: 'batch-delete',
          label: tr(`删除已选 ${cnt} 封邮件`, `Delete ${cnt} Selected`, `選択した ${cnt} 件を削除`),
          icon: <Trash2 size={13} />,
          shortcut: 'Del',
          danger: true,
          onClick: () => runBatch('delete'),
        },
        { id: 'batch-div2', divider: true },
        {
          id: 'batch-clear',
          label: tr('取消多选', 'Clear Selection', '選択を解除'),
          icon: <X size={13} />,
          shortcut: 'Esc',
          onClick: () => onSelectionChange({ multiMode: false, checkedIds: [] }),
        },
      ];
      setCtxMenu({ x: e.clientX, y: e.clientY, items: batchItems });
      return;
    }

    const accFolders = folders.filter((f) => f.accountId === msg.accountId && f.id !== msg.folderId);
    const moveSubItems: ContextMenuItem[] = accFolders.map((f) => ({
      id: `mv-${f.id}`,
      label: f.displayName,
      icon: <FolderInput size={13} />,
      onClick: () => onMoveMessage(msg, f.id, f.role),
    }));

    const items: ContextMenuItem[] = [];
    if (msg.folderRole === 'drafts') {
      items.push({
        id: 'resume-draft',
        label: tr('继续编辑草稿', 'Continue Editing Draft', '下書きを編集'),
        icon: <Edit3 size={13} />,
        onClick: () => onResumeDraft(msg),
      });
    }
    items.push(
      {
        id: 'open-standalone',
        label: tr('在独立窗口打开', 'Open in Standalone Window', '別ウィンドウで開く'),
        icon: <ExternalLink size={13} />,
        shortcut: 'Enter',
        onClick: () => onOpenStandalone(msg),
      },
      { id: 'd1', divider: true },
      {
        id: 'reply',
        label: t('回复'),
        icon: <Reply size={13} />,
        shortcut: 'R',
        onClick: () => onReply(msg, false),
      },
      {
        id: 'reply-all',
        label: t('全部回复'),
        icon: <ReplyAll size={13} />,
        shortcut: 'A',
        onClick: () => onReply(msg, true),
      },
      {
        id: 'forward',
        label: t('转发'),
        icon: <Forward size={13} />,
        shortcut: 'F',
        onClick: () => onForward(msg),
      },
      { id: 'd2', divider: true },
      {
        id: 'toggle-read',
        label: msg.isRead ? t('标为未读') : t('标为已读'),
        icon: msg.isRead ? <Mail size={13} /> : <MailOpen size={13} />,
        shortcut: 'U',
        onClick: () => onToggleRead(msg),
      },
      {
        id: 'toggle-star',
        label: msg.isStarred ? t('取消星标') : t('加星标'),
        icon: <Star size={13} fill={msg.isStarred ? '#f59e0b' : 'none'} color={msg.isStarred ? '#f59e0b' : 'currentColor'} />,
        shortcut: 'S',
        onClick: () => onToggleStar(msg),
      },
      {
        id: 'archive',
        label: t('归档'),
        icon: <Archive size={13} />,
        shortcut: 'E',
        onClick: () => onArchive(msg),
      },
      ...(moveSubItems.length > 0
        ? [
            {
              id: 'move-to',
              label: tr('移动到文件夹', 'Move to Folder', 'フォルダへ移動'),
              icon: <FolderInput size={13} />,
              children: moveSubItems,
            },
          ]
        : []),
      {
        id: 'delete',
        label: msg.folderRole === 'trash' ? tr('永久删除', 'Delete Permanently', '完全に削除') : t('删除'),
        icon: <Trash2 size={13} />,
        shortcut: 'Del',
        danger: true,
        onClick: () => onDelete(msg),
      },
      { id: 'd3', divider: true },
      {
        id: 'filter-sender',
        label: tr('筛选此发件人往来邮件', 'Filter by This Sender', 'この差出人で絞り込む'),
        icon: <Filter size={13} />,
        onClick: () => onSearchChange(msg.from.address),
      },
      {
        id: 'copy-sender',
        label: tr('复制发件人邮箱', 'Copy Sender Address', '差出人アドレスをコピー'),
        icon: <Copy size={13} />,
        onClick: () => onCopyHighlight(msg.from.address, msg.from.address),
      },
    );

    setCtxMenu({ x: e.clientX, y: e.clientY, items });
  };

  const rowHandlersRef = useRef<RowHandlers>({
    onClick: handleRowClick,
    onDoubleClick: (msg, e) => {
      if (e.shiftKey || e.ctrlKey || e.metaKey || multiMode) return;
      if (msg.folderRole === 'drafts') onResumeDraft(msg);
      else onOpenStandalone(msg);
    },
    onContextMenu: openRowContextMenu,
    onToggleCheck: toggleCheck,
    onResumeDraft,
    onToggleRead,
    onToggleStar,
    onArchive,
    onDelete,
    onCopyHighlight: handleCopy,
  });
  rowHandlersRef.current = {
    onClick: handleRowClick,
    onDoubleClick: (msg, e) => {
      if (e.shiftKey || e.ctrlKey || e.metaKey || multiMode) return;
      if (msg.folderRole === 'drafts') onResumeDraft(msg);
      else onOpenStandalone(msg);
    },
    onContextMenu: openRowContextMenu,
    onToggleCheck: toggleCheck,
    onResumeDraft,
    onToggleRead,
    onToggleStar,
    onArchive,
    onDelete,
    onCopyHighlight: handleCopy,
  };

  const draftBadgeLabel = tr('草稿', 'Draft', '下書き');
  const editDraftLabel = tr('继续编辑草稿', 'Edit Draft', '下書きを編集');
  const markUnreadLabel = t('标为未读');
  const markReadLabel = t('标为已读');
  const unstarLabel = t('取消星标');
  const starLabel = t('加星标');
  const archiveLabel = t('归档');
  const deleteLabel = t('删除');
  const copiedLabel = t('已复制');
  const unknownSenderLabel = t('未知发件人');

  return (
    <section
      className="list-pane"
      aria-label={title}
      style={width ? { width, minWidth: width, maxWidth: width } : undefined}
    >
      <div className="list-header">
        <div className="search-row" style={{ position: 'relative' }}>
          <div className="search-box">
            <Search size={13} style={{ color: 'var(--ink-3)', flexShrink: 0 }} />
            <input
              id="unimail-search-input"
              type="text"
              placeholder={tr('搜索邮件… 支持 from: / subject: / is:unread', 'Search mail… (from:, subject:, is:unread)', 'メール検索… (from: / subject: / is:unread)')}
              value={searchText}
              onFocus={() => setSearchFocused(true)}
              onBlur={() => setTimeout(() => setSearchFocused(false), 140)}
              onChange={(e) => onSearchChange(e.target.value)}
            />
            {searchText && (
              <button
                type="button"
                className="search-clear-btn"
                title={t('清除搜索')}
                onClick={() => onSearchChange('')}
              >
                <X size={10} />
              </button>
            )}
          </div>
          <button
            type="button"
            className="btn-icon"
            style={{ color: multiMode ? 'var(--accent)' : undefined }}
            title={tr('批量多选（也支持按住 Shift / Ctrl 点击）', 'Multi-select (or Shift/Ctrl+Click)', '複数選択（Shift / Ctrl クリック対応）')}
            onClick={() => {
              onSelectionChange({ multiMode: !multiMode, checkedIds: [] });
            }}
          >
            <CheckSquare size={14} />
          </button>
          <button
            type="button"
            className="btn-icon"
            title={t('列表显示偏好')}
            onClick={() => setShowOptions((v) => !v)}
          >
            <SlidersHorizontal size={14} />
          </button>

          {showOptions && (
            <div className="popover-panel">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <strong style={{ fontSize: 12.5 }}>{t('列表显示设置')}</strong>
                <button
                  type="button"
                  style={{ border: 'none', background: 'transparent', fontSize: 12, color: 'var(--accent)' }}
                  onClick={() => setShowOptions(false)}
                >
                  {t('完成')}
                </button>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>{t('行距密度')}</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  {(['compact', 'comfortable', 'spacious'] as const).map((d) => (
                    <button
                      key={d}
                      type="button"
                      className={`filter-chip ${prefs.listDensity === d ? 'active' : ''}`}
                      onClick={() => onUpdatePrefs({ listDensity: d })}
                    >
                      {d === 'compact' ? t('紧凑') : d === 'comfortable' ? t('舒适') : t('宽松')}
                    </button>
                  ))}
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>{t('摘要行数')}</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  {[0, 1, 2, 3].map((n) => (
                    <button
                      key={n}
                      type="button"
                      className={`filter-chip ${prefs.listPreviewLines === n ? 'active' : ''}`}
                      onClick={() => onUpdatePrefs({ listPreviewLines: n })}
                    >
                      {tr(`${n}行`, `${n}`, `${n}行`)}
                    </button>
                  ))}
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>{t('主标题优先')}</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  <button
                    type="button"
                    className={`filter-chip ${prefs.listTitleFirst === 'sender' ? 'active' : ''}`}
                    onClick={() => onUpdatePrefs({ listTitleFirst: 'sender' })}
                  >
                    {t('发件人')}
                  </button>
                  <button
                    type="button"
                    className={`filter-chip ${prefs.listTitleFirst === 'subject' ? 'active' : ''}`}
                    onClick={() => onUpdatePrefs({ listTitleFirst: 'subject' })}
                  >
                    {t('主题')}
                  </button>
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>{t('自动标已读')}</span>
                <select
                  className="input-field"
                  style={{ width: 108, padding: '2px 6px', fontSize: 11.5 }}
                  value={prefs.autoMarkReadDelay}
                  onChange={(e) => onUpdatePrefs({ autoMarkReadDelay: Number(e.target.value) })}
                >
                  <option value={0}>{t('立即')}</option>
                  <option value={2}>{t('延迟 2 秒')}</option>
                  <option value={5}>{t('延迟 5 秒')}</option>
                  <option value={-1}>{t('仅手动')}</option>
                </select>
              </div>

              {[
                { key: 'listDateGrouping', label: t('按日期分组') },
                { key: 'listConversationFold', label: t('按主题折叠会话') },
                { key: 'showListAvatars', label: t('显示发件人头像') },
                { key: 'showListHighlights', label: t('列表行内显示胶囊') },
                { key: 'showAccountBadges', label: t('显示极简账号来源') },
              ].map((item) => (
                <label
                  key={item.key}
                  style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12, cursor: 'pointer' }}
                >
                  <span>{item.label}</span>
                  <input
                    type="checkbox"
                    checked={Boolean(prefs[item.key as keyof AppPreferences])}
                    onChange={(e) => onUpdatePrefs({ [item.key]: e.target.checked })}
                  />
                </label>
              ))}
            </div>
          )}
        </div>

        {/* Smart Search Operator Helper Chips when search field is focused & empty */}
        {searchFocused && !searchText && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 5, flexWrap: 'wrap' }}>
            <div style={{ display: 'flex', gap: 4 }}>
              {(
                [
                  [t('未读'), 'is:unread '],
                  [t('含附件'), 'has:attachment '],
                  [t('星标'), 'is:starred '],
                ] as const
              ).map(([lbl, tok]) => (
                <button
                  key={tok}
                  type="button"
                  className="filter-chip"
                  style={{ padding: '2px 7px', fontSize: 10.8, border: '1px solid var(--hairline)' }}
                  onMouseDown={(e) => {
                    e.preventDefault();
                    onSearchChange(tok);
                  }}
                >
                  {lbl}
                </button>
              ))}
            </div>
            <span style={{ fontSize: 10, color: 'var(--ink-3)', fontFamily: 'ui-monospace, Consolas, monospace' }}>
              from: / subject:
            </span>
          </div>
        )}

        {/* Clean macOS Flat Underline Filter Bar */}
        <div className="filter-row">
          <div className="filter-tabs">
            {(
              [
                ['all', t('全部')],
                ['unread', t('未读')],
                ['starred', t('星标')],
                ['attachments', t('含附件')],
              ] as const
            ).map(([k, lbl]) => (
              <button
                key={k}
                type="button"
                className={`filter-tab-btn ${filter === k ? 'active' : ''}`}
                onClick={() => onFilterChange(k)}
              >
                {lbl}
              </button>
            ))}
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, paddingBottom: 4 }}>
            {unreadIds.length > 0 && (
              <button
                type="button"
                className="btn-icon"
                style={{ width: 22, height: 22 }}
                title={tr(`将当前列表 ${unreadIds.length} 封未读全部标为已读`, `Mark all ${unreadIds.length} visible as read`, `表示中の未読 ${unreadIds.length} 件をすべて既読にする`)}
                onClick={() => onBatchAction(unreadIds, 'read')}
              >
                <CheckCheck size={12.5} />
              </button>
            )}
            <button
              type="button"
              className="btn-icon"
              style={{ width: 22, height: 22 }}
              title={ascending ? t('当前按最早优先，点击切最新优先') : t('当前按最新优先，点击切最早优先')}
              onClick={() => setAscending((v) => !v)}
            >
              <ArrowUpDown size={12} />
            </button>
            <span style={{ fontSize: 11.5, color: 'var(--ink-3)', fontVariantNumeric: 'tabular-nums' }}>
              {displayedMessages.length}
            </span>
          </div>
        </div>

        {/* Trash Empty Banner */}
        {isTrashView && displayedMessages.length > 0 && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '5px 8px', borderRadius: 7, background: 'rgba(229,72,77,0.09)', fontSize: 11.5, color: '#e5484d' }}>
            <span>{tr('废纸篓中的邮件可一键清空', 'Clear all emails in Trash', 'ゴミ箱のメールを一括削除できます')}</span>
            <button
              type="button"
              className="filter-status-clear"
              style={{ background: '#e5484d', color: '#fff' }}
              onClick={onEmptyTrash}
            >
              {tr('清空废纸篓', 'Empty Trash', 'ゴミ箱を空にする')}
            </button>
          </div>
        )}

        {/* Active Search / Filter Match Indicator + One-Click Clear Pill */}
        {hasActiveFilter && (
          <div className="filter-status-bar">
            <span style={{ fontWeight: 600 }}>
              {tr(
                `匹配 ${displayedMessages.length} 封邮件`,
                `${displayedMessages.length} matching email${displayedMessages.length === 1 ? '' : 's'}`,
                `${displayedMessages.length} 件一致`,
              )}
            </span>
            <button
              type="button"
              className="filter-status-clear"
              onClick={() => {
                onSearchChange('');
                onFilterChange('all');
                onAccountFilterChange('');
              }}
            >
              {t('清除筛选')}
            </button>
          </div>
        )}

        {/* Batch Action Strip when Multi-Select Active */}
        {(multiMode || checkedIds.length > 0) && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '5px 8px', borderRadius: 7, background: 'var(--accent-soft)', fontSize: 11.5 }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <span style={{ fontWeight: 600, color: 'var(--accent)' }}>
                {tr(`已选 ${checkedIds.length} 封`, `${checkedIds.length} selected`, `${checkedIds.length} 件選択中`)}
              </span>
              <button
                type="button"
                style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--ink-2)', textDecoration: 'underline' }}
                onClick={() =>
                  onSelectionChange({
                    multiMode: true,
                    checkedIds: checkedIds.length === orderedIds.length ? [] : orderedIds,
                  })
                }
              >
                {checkedIds.length === orderedIds.length
                  ? tr('取消全选', 'None', '解除')
                  : tr('全选', 'All', '全選択')}
              </button>
              <button
                type="button"
                style={{ border: 'none', background: 'transparent', fontSize: 11, color: 'var(--ink-3)' }}
                onClick={() => onSelectionChange({ multiMode: false, checkedIds: [] })}
              >
                {tr('退出', 'Done', '終了')}
              </button>
            </div>
            <div style={{ display: 'flex', gap: 3 }}>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量已读')} onClick={() => runBatch('read')}><MailOpen size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量星标')} onClick={() => runBatch('star')}><Star size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量归档')} onClick={() => runBatch('archive')}><Archive size={13} /></button>
              <button type="button" className="btn-icon btn-danger" style={{ width: 24, height: 24 }} title={tr('批量删除 (Del)', 'Delete Selected (Del)', '一括削除 (Del)')} onClick={() => runBatch('delete')}><Trash2 size={13} /></button>
            </div>
          </div>
        )}

        {/* Calm Account Filter Strip */}
        {accounts.length > 1 && (
          <div className="account-filter-strip">
            <button
              type="button"
              className={`account-chip ${accountFilterId === '' ? 'active' : ''}`}
              onClick={() => onAccountFilterChange('')}
            >
              <span style={{ width: 5, height: 5, borderRadius: '50%', background: 'var(--accent)' }} />
              <span>{t('全部')}</span>
            </button>
            {accounts.map((acc) => {
              const col = ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3';
              return (
                <button
                  key={acc.id}
                  type="button"
                  className={`account-chip ${accountFilterId === acc.id ? 'active' : ''}`}
                  onClick={() => onAccountFilterChange(acc.id)}
                >
                  <span style={{ width: 5, height: 5, borderRadius: '50%', background: col }} />
                  <span>{acc.displayName}</span>
                </button>
              );
            })}
          </div>
        )}
      </div>

      <div className="list-scroll" ref={listScrollRef} onScroll={handleListScroll}>
        {displayedMessages.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '56px 18px', color: 'var(--ink-3)' }}>
            <Mail size={30} style={{ opacity: 0.35, marginBottom: 8 }} />
            <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--ink-2)' }}>{t('当前视图暂无邮件')}</div>
          </div>
        ) : (
          <>
            {visibleGroups.map((g) => (
              <div key={g.label || 'all'}>
                {g.label && <div className="date-group-label">{g.label}</div>}
                {g.items.map((msg) => {
                  const acc = accountMap[msg.accountId];
                  const accColor = acc ? ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3' : '#0071e3';
                  const accTag = acc ? shortAccountTag(acc) : '';
                  const isChecked = checkedSet.has(msg.id);
                  const isSelected = isChecked || (!multiMode && selectedId === msg.id);
                  const rowCopiedId =
                    copiedId && msg.highlights?.some((h) => h.id === copiedId) ? copiedId : null;
                  return (
                    <MessageRow
                      key={msg.id}
                      msg={msg}
                      accColor={accColor}
                      accTag={accTag}
                      isChecked={isChecked}
                      isSelected={isSelected}
                      multiMode={multiMode}
                      density={prefs.listDensity}
                      titleFirst={prefs.listTitleFirst}
                      showAvatars={prefs.showListAvatars}
                      showAccountBadges={prefs.showAccountBadges}
                      previewLines={prefs.listPreviewLines}
                      showHighlights={prefs.showListHighlights}
                      timeLabel={formatShortTime(msg.date)}
                      copiedHighlightId={rowCopiedId}
                      draftBadgeLabel={draftBadgeLabel}
                      editDraftLabel={editDraftLabel}
                      markUnreadLabel={markUnreadLabel}
                      markReadLabel={markReadLabel}
                      unstarLabel={unstarLabel}
                      starLabel={starLabel}
                      archiveLabel={archiveLabel}
                      deleteLabel={deleteLabel}
                      copiedLabel={copiedLabel}
                      unknownSenderLabel={unknownSenderLabel}
                      handlersRef={rowHandlersRef}
                    />
                  );
                })}
              </div>
            ))}
            {renderLimit < displayedMessages.length && (
              <div style={{ padding: '6px 8px 4px', textAlign: 'center' }}>
                <button
                  type="button"
                  className="btn"
                  style={{ width: '100%', fontSize: 11.5, color: 'var(--ink-2)' }}
                  onClick={() => setRenderLimit((prev) => Math.min(displayedMessages.length, prev + RENDER_WINDOW_STEP))}
                >
                  {tr(
                    `显示更多（已渲染 ${renderLimit} / ${displayedMessages.length} 封）`,
                    `Show more (${renderLimit} / ${displayedMessages.length})`,
                    `さらに表示 (${renderLimit} / ${displayedMessages.length} 件)`,
                  )}
                </button>
              </div>
            )}
          </>
        )}

        {canLoadOlder && (
          <div style={{ padding: '10px 8px 6px', textAlign: 'center' }}>
            <button
              type="button"
              className="btn"
              style={{ width: '100%', fontSize: 12, color: 'var(--ink-2)' }}
              disabled={loadingOlder}
              onClick={onLoadOlder}
            >
              <RefreshCw size={12} className={loadingOlder ? 'spin' : ''} />
              {loadingOlder
                ? tr('正在拉取更早邮件…', 'Loading older emails…', '過去のメールを取得中…')
                : tr('拉取更早 200 封邮件', 'Load 200 Older Emails', 'さらに古いメールを200件読み込む')}
            </button>
          </div>
        )}
      </div>

      {ctxMenu && <ContextMenu x={ctxMenu.x} y={ctxMenu.y} items={ctxMenu.items} onClose={() => setCtxMenu(null)} />}
    </section>
  );
});
