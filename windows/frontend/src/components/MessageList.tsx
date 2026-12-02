import React, { useMemo, useState } from 'react';
import {
  Search, SlidersHorizontal, Star, Paperclip, MailOpen, Mail,
  ArrowUpDown, CheckSquare, Archive, Trash2, Copy, Check,
} from 'lucide-react';
import {
  AppPreferences, MailAccount, MailMessage, SmartHighlight,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';

interface MessageListProps {
  title: string;
  messages: MailMessage[];
  accounts: MailAccount[];
  selectedId: string | null;
  searchText: string;
  filter: 'all' | 'unread' | 'starred' | 'attachments';
  accountFilterId: string;
  prefs: AppPreferences;
  onSearchChange: (v: string) => void;
  onFilterChange: (f: 'all' | 'unread' | 'starred' | 'attachments') => void;
  onAccountFilterChange: (id: string) => void;
  onSelectMessage: (msg: MailMessage) => void;
  onOpenStandalone: (msg: MailMessage) => void;
  onToggleRead: (msg: MailMessage) => void;
  onToggleStar: (msg: MailMessage) => void;
  onBatchAction: (ids: string[], action: 'read' | 'star' | 'archive' | 'delete') => void;
  onCopyHighlight: (val: string, label: string) => void;
  onUpdatePrefs: (patch: Partial<AppPreferences>) => void;
}

function shortAccountTag(acc?: MailAccount): string {
  if (!acc) return '';
  switch (acc.providerId) {
    case 'qq': return 'QQ';
    case 'netease-163': return '163';
    case 'netease-126': return '126';
    case 'aliyun-enterprise': return '阿里';
    case 'tencent-exmail': return '企邮';
    case 'icloud': return 'iCloud';
    case 'gmail': return 'Gmail';
    case 'outlook': return 'Outlook';
    case 'feishu': return '飞书';
    default: return acc.displayName.slice(0, 4);
  }
}

function formatShortTime(iso: string): string {
  const d = new Date(iso);
  const now = new Date();
  if (d.toDateString() === now.toDateString()) {
    return d.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
  }
  const yest = new Date(now);
  yest.setDate(now.getDate() - 1);
  if (d.toDateString() === yest.toDateString()) {
    return '昨天 ' + d.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit', hour12: false });
  }
  return `${d.getMonth() + 1}/${d.getDate()}`;
}

function dateBucket(iso: string): string {
  const d = new Date(iso);
  const now = new Date();
  if (d.toDateString() === now.toDateString()) return '今天';
  const yest = new Date(now);
  yest.setDate(now.getDate() - 1);
  if (d.toDateString() === yest.toDateString()) return '昨天';
  const diffDays = (now.getTime() - d.getTime()) / (1000 * 3600 * 24);
  if (diffDays <= 7) return '近 7 天';
  return '更早';
}

function normalizeThreadSubj(s: string): string {
  return s.toLowerCase().replace(/^((re|fw|fwd|回复|转发)\s*[:：]\s*)+/i, '').trim();
}

export const MessageList: React.FC<MessageListProps> = ({
  title,
  messages,
  accounts,
  selectedId,
  searchText,
  filter,
  accountFilterId,
  prefs,
  onSearchChange,
  onFilterChange,
  onAccountFilterChange,
  onSelectMessage,
  onOpenStandalone,
  onToggleRead,
  onToggleStar,
  onBatchAction,
  onCopyHighlight,
  onUpdatePrefs,
}) => {
  const [showOptions, setShowOptions] = useState(false);
  const [ascending, setAscending] = useState(false);
  const [multiMode, setMultiMode] = useState(false);
  const [checkedIds, setCheckedIds] = useState<string[]>([]);
  const [copiedId, setCopiedId] = useState<string | null>(null);

  const accountMap = useMemo(() => {
    const m: Record<string, MailAccount> = {};
    accounts.forEach((a) => (m[a.id] = a));
    return m;
  }, [accounts]);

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
  }, [displayedMessages, prefs.listDateGrouping]);

  const toggleCheck = (id: string) => {
    setCheckedIds((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  };

  const runBatch = (act: 'read' | 'star' | 'archive' | 'delete') => {
    if (checkedIds.length === 0) return;
    onBatchAction(checkedIds, act);
    setCheckedIds([]);
    setMultiMode(false);
  };

  const handleCopy = (hl: SmartHighlight, e: React.MouseEvent) => {
    e.stopPropagation();
    onCopyHighlight(hl.copyValue, hl.label);
    setCopiedId(hl.id);
    setTimeout(() => setCopiedId((cur) => (cur === hl.id ? null : cur)), 1500);
  };

  return (
    <section className="list-pane" aria-label={title}>
      <div className="list-header">
        <div className="search-row" style={{ position: 'relative' }}>
          <div className="search-box">
            <Search size={13} style={{ color: 'var(--ink-3)', flexShrink: 0 }} />
            <input
              id="unimail-search-input"
              type="text"
              placeholder="搜索邮件... (Ctrl+F)"
              value={searchText}
              onChange={(e) => onSearchChange(e.target.value)}
            />
          </div>
          <button
            type="button"
            className="btn-icon"
            style={{ color: multiMode ? 'var(--accent)' : undefined }}
            title="批量多选"
            onClick={() => {
              setMultiMode((v) => !v);
              setCheckedIds([]);
            }}
          >
            <CheckSquare size={14} />
          </button>
          <button
            type="button"
            className="btn-icon"
            title="列表显示偏好"
            onClick={() => setShowOptions((v) => !v)}
          >
            <SlidersHorizontal size={14} />
          </button>

          {showOptions && (
            <div className="popover-panel">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                <strong style={{ fontSize: 12.5 }}>列表显示设置</strong>
                <button
                  type="button"
                  style={{ border: 'none', background: 'transparent', fontSize: 12, color: 'var(--accent)' }}
                  onClick={() => setShowOptions(false)}
                >
                  完成
                </button>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>行距密度</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  {(['compact', 'comfortable', 'spacious'] as const).map((d) => (
                    <button
                      key={d}
                      type="button"
                      className={`filter-chip ${prefs.listDensity === d ? 'active' : ''}`}
                      onClick={() => onUpdatePrefs({ listDensity: d })}
                    >
                      {d === 'compact' ? '紧凑' : d === 'comfortable' ? '舒适' : '宽松'}
                    </button>
                  ))}
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>摘要行数</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  {[0, 1, 2, 3].map((n) => (
                    <button
                      key={n}
                      type="button"
                      className={`filter-chip ${prefs.listPreviewLines === n ? 'active' : ''}`}
                      onClick={() => onUpdatePrefs({ listPreviewLines: n })}
                    >
                      {n}行
                    </button>
                  ))}
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>主标题优先</span>
                <div style={{ display: 'flex', gap: 3 }}>
                  <button
                    type="button"
                    className={`filter-chip ${prefs.listTitleFirst === 'sender' ? 'active' : ''}`}
                    onClick={() => onUpdatePrefs({ listTitleFirst: 'sender' })}
                  >
                    发件人
                  </button>
                  <button
                    type="button"
                    className={`filter-chip ${prefs.listTitleFirst === 'subject' ? 'active' : ''}`}
                    onClick={() => onUpdatePrefs({ listTitleFirst: 'subject' })}
                  >
                    主题
                  </button>
                </div>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: 12 }}>
                <span>自动标已读</span>
                <select
                  className="input-field"
                  style={{ width: 102, padding: '2px 6px', fontSize: 11.5 }}
                  value={prefs.autoMarkReadDelay}
                  onChange={(e) => onUpdatePrefs({ autoMarkReadDelay: Number(e.target.value) })}
                >
                  <option value={0}>立即</option>
                  <option value={2}>延迟 2 秒</option>
                  <option value={5}>延迟 5 秒</option>
                  <option value={-1}>仅手动</option>
                </select>
              </div>

              {[
                { key: 'listDateGrouping', label: '按日期分组' },
                { key: 'listConversationFold', label: '按主题折叠会话' },
                { key: 'showListAvatars', label: '显示发件人头像' },
                { key: 'showListHighlights', label: '列表行内显示胶囊' },
                { key: 'showAccountBadges', label: '显示极简账号来源' },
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

        {/* Clean macOS Flat Underline Filter Bar */}
        <div className="filter-row">
          <div className="filter-tabs">
            {(
              [
                ['all', '全部'],
                ['unread', '未读'],
                ['starred', '星标'],
                ['attachments', '含附件'],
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
            <button
              type="button"
              className="btn-icon"
              style={{ width: 22, height: 22 }}
              title={ascending ? '当前按最早优先，点击切最新优先' : '当前按最新优先，点击切最早优先'}
              onClick={() => setAscending((v) => !v)}
            >
              <ArrowUpDown size={12} />
            </button>
            <span style={{ fontSize: 11.5, color: 'var(--ink-3)', fontVariantNumeric: 'tabular-nums' }}>
              {displayedMessages.length}
            </span>
          </div>
        </div>

        {/* Batch Action Strip when Multi-Select Active */}
        {multiMode && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '4px 6px', borderRadius: 7, background: 'var(--accent-soft)', fontSize: 11.5 }}>
            <span style={{ fontWeight: 600, color: 'var(--accent)' }}>已选 {checkedIds.length} 封</span>
            <div style={{ display: 'flex', gap: 4 }}>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title="批量已读" onClick={() => runBatch('read')}><MailOpen size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title="批量星标" onClick={() => runBatch('star')}><Star size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title="批量归档" onClick={() => runBatch('archive')}><Archive size={13} /></button>
              <button type="button" className="btn-icon btn-danger" style={{ width: 24, height: 24 }} title="批量删除" onClick={() => runBatch('delete')}><Trash2 size={13} /></button>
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
              <span>全部</span>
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

      <div className="list-scroll">
        {displayedMessages.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '56px 18px', color: 'var(--ink-3)' }}>
            <Mail size={30} style={{ opacity: 0.35, marginBottom: 8 }} />
            <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--ink-2)' }}>当前视图暂无邮件</div>
          </div>
        ) : (
          grouped.map((g) => (
            <div key={g.label || 'all'}>
              {g.label && <div className="date-group-label">{g.label}</div>}
              {g.items.map((msg) => {
                const acc = accountMap[msg.accountId];
                const accColor = acc ? ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3' : '#0071e3';
                const isSelected = selectedId === msg.id;
                const senderName = msg.from.name || msg.from.address || '未知发件人';
                const primaryLine = prefs.listTitleFirst === 'subject' ? msg.subject : senderName;
                const secondaryLine = prefs.listTitleFirst === 'subject' ? senderName : msg.subject;

                return (
                  <div
                    key={msg.id}
                    draggable
                    onDragStart={(e) => {
                      e.dataTransfer.setData('text/unimail-message-id', msg.id);
                      e.dataTransfer.effectAllowed = 'move';
                    }}
                    className={`msg-row density-${prefs.listDensity} ${!msg.isRead ? 'unread' : ''}`}
                    style={
                      isSelected
                        ? {
                            background: `${accColor}18`,
                            borderColor: `${accColor}42`,
                          }
                        : undefined
                    }
                    onClick={() => (multiMode ? toggleCheck(msg.id) : onSelectMessage(msg))}
                    onDoubleClick={() => onOpenStandalone(msg)}
                  >
                    {/* Quiet 2-button left gutter matching macOS exactly */}
                    <div className="msg-gutter">
                      {multiMode ? (
                        <input
                          type="checkbox"
                          checked={checkedIds.includes(msg.id)}
                          onChange={() => toggleCheck(msg.id)}
                          onClick={(e) => e.stopPropagation()}
                        />
                      ) : (
                        <>
                          <button
                            type="button"
                            className={`gutter-btn ${!msg.isRead ? 'visible' : ''}`}
                            title={msg.isRead ? '标为未读' : '标为已读'}
                            onClick={(e) => {
                              e.stopPropagation();
                              onToggleRead(msg);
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
                            title={msg.isStarred ? '取消星标' : '加星标'}
                            onClick={(e) => {
                              e.stopPropagation();
                              onToggleStar(msg);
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

                    {prefs.showListAvatars && (
                      <div
                        className="avatar-circle"
                        style={{ width: 28, height: 28, fontSize: 11, background: `${accColor}1f`, color: accColor, marginTop: 2 }}
                      >
                        {senderName.slice(0, 1).toUpperCase()}
                      </div>
                    )}

                    <div className="msg-body-col">
                      <div className="msg-top-line">
                        <span className="msg-sender">{primaryLine}</span>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 4, flexShrink: 0 }}>
                          {msg.hasAttachments && <Paperclip size={11} style={{ color: 'var(--ink-3)' }} />}
                          <span className="msg-time" style={!msg.isRead ? { color: accColor, fontWeight: 600 } : undefined}>
                            {formatShortTime(msg.date)}
                          </span>
                        </div>
                      </div>

                      <div className="msg-subject-line">
                        <span className="msg-subject">{secondaryLine}</span>
                        {prefs.showAccountBadges && acc && (
                          <span className="msg-provider-mini">
                            <span style={{ width: 4.5, height: 4.5, borderRadius: '50%', background: accColor, opacity: 0.85 }} />
                            <span>{shortAccountTag(acc)}</span>
                          </span>
                        )}
                      </div>

                      {prefs.listPreviewLines > 0 && msg.snippet && (
                        <div className="msg-snippet" style={{ WebkitLineClamp: prefs.listPreviewLines }}>
                          {msg.snippet}
                        </div>
                      )}

                      {prefs.showListHighlights && msg.highlights && msg.highlights.length > 0 && (
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 4 }}>
                          {msg.highlights.slice(0, 1).map((hl) => {
                            const cls =
                              copiedId === hl.id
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
                                onClick={(e) => handleCopy(hl, e)}
                              >
                                {copiedId === hl.id ? <Check size={9} /> : <Copy size={9} />}
                                <span>{copiedId === hl.id ? `已复制` : hl.label}</span>
                              </button>
                            );
                          })}
                        </div>
                      )}
                    </div>
                  </div>
                );
              })}
            </div>
          ))
        )}
      </div>
    </section>
  );
};
