import React, { useMemo, useState } from 'react';
import {
  Search, SlidersHorizontal, Star, Paperclip, MailOpen, Mail,
  ArrowUpDown, CheckSquare, Archive, Trash2, Copy, Check, X,
} from 'lucide-react';
import {
  AppPreferences, MailAccount, MailMessage, SmartHighlight,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { useI18n } from '../i18n';

interface MessageListProps {
  width?: number;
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
  onArchive: (msg: MailMessage) => void;
  onDelete: (msg: MailMessage) => void;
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

export const MessageList: React.FC<MessageListProps> = ({
  width,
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
  onArchive,
  onDelete,
  onBatchAction,
  onCopyHighlight,
  onUpdatePrefs,
}) => {
  const { t, tr, locale } = useI18n();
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

  const formatShortTime = (iso: string): string => {
    const d = new Date(iso);
    const now = new Date();
    if (d.toDateString() === now.toDateString()) {
      return d.toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit', hour12: false });
    }
    const yest = new Date(now);
    yest.setDate(now.getDate() - 1);
    if (d.toDateString() === yest.toDateString()) {
      return `${t('昨天')} ${d.toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit', hour12: false })}`;
    }
    return d.toLocaleDateString(locale, { month: 'numeric', day: 'numeric' });
  };

  const dateBucket = (iso: string): string => {
    const d = new Date(iso);
    const now = new Date();
    if (d.toDateString() === now.toDateString()) return t('今天');
    const yest = new Date(now);
    yest.setDate(now.getDate() - 1);
    if (d.toDateString() === yest.toDateString()) return t('昨天');
    const diffDays = (now.getTime() - d.getTime()) / (1000 * 3600 * 24);
    if (diffDays <= 7) return t('近 7 天');
    return t('更早');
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

  const hasActiveFilter = Boolean(searchText.trim() || filter !== 'all' || accountFilterId);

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
    <section className="list-pane" aria-label={title} style={width ? { width } : undefined}>
      <div className="list-header">
        <div className="search-row" style={{ position: 'relative' }}>
          <div className="search-box">
            <Search size={13} style={{ color: 'var(--ink-3)', flexShrink: 0 }} />
            <input
              id="unimail-search-input"
              type="text"
              placeholder={t('搜索邮件... (Ctrl+F)')}
              value={searchText}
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
            title={t('批量多选')}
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
        {multiMode && (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '4px 6px', borderRadius: 7, background: 'var(--accent-soft)', fontSize: 11.5 }}>
            <span style={{ fontWeight: 600, color: 'var(--accent)' }}>
              {tr(`已选 ${checkedIds.length} 封`, `${checkedIds.length} selected`, `${checkedIds.length} 件選択中`)}
            </span>
            <div style={{ display: 'flex', gap: 4 }}>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量已读')} onClick={() => runBatch('read')}><MailOpen size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量星标')} onClick={() => runBatch('star')}><Star size={13} /></button>
              <button type="button" className="btn-icon" style={{ width: 24, height: 24 }} title={t('批量归档')} onClick={() => runBatch('archive')}><Archive size={13} /></button>
              <button type="button" className="btn-icon btn-danger" style={{ width: 24, height: 24 }} title={t('批量删除')} onClick={() => runBatch('delete')}><Trash2 size={13} /></button>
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

      <div className="list-scroll">
        {displayedMessages.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '56px 18px', color: 'var(--ink-3)' }}>
            <Mail size={30} style={{ opacity: 0.35, marginBottom: 8 }} />
            <div style={{ fontSize: 13, fontWeight: 600, color: 'var(--ink-2)' }}>{t('当前视图暂无邮件')}</div>
          </div>
        ) : (
          grouped.map((g) => (
            <div key={g.label || 'all'}>
              {g.label && <div className="date-group-label">{g.label}</div>}
              {g.items.map((msg) => {
                const acc = accountMap[msg.accountId];
                const accColor = acc ? ACCOUNT_COLOR_HEX[acc.color] ?? '#0071e3' : '#0071e3';
                const isSelected = selectedId === msg.id;
                const senderName = msg.from.name || msg.from.address || t('未知发件人');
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
                    {/* Floating Trailing Hover Quick-Actions (outside multi-select) */}
                    {!multiMode && (
                      <div className="msg-row-quick-actions" onClick={(e) => e.stopPropagation()}>
                        <button
                          type="button"
                          className="msg-row-quick-btn"
                          title={msg.isRead ? t('标为未读') : t('标为已读')}
                          onClick={() => onToggleRead(msg)}
                        >
                          {msg.isRead ? <Mail size={12} /> : <MailOpen size={12} />}
                        </button>
                        <button
                          type="button"
                          className="msg-row-quick-btn"
                          title={msg.isStarred ? t('取消星标') : t('加星标')}
                          onClick={() => onToggleStar(msg)}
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
                          title={t('归档')}
                          onClick={() => onArchive(msg)}
                        >
                          <Archive size={12} />
                        </button>
                        <button
                          type="button"
                          className="msg-row-quick-btn danger"
                          title={t('删除')}
                          onClick={() => onDelete(msg)}
                        >
                          <Trash2 size={12} />
                        </button>
                      </div>
                    )}

                    {/* Quiet 2-button left gutter matching macOS */}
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
                            title={msg.isRead ? t('标为未读') : t('标为已读')}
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
                            title={msg.isStarred ? t('取消星标') : t('加星标')}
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
                                <span>{copiedId === hl.id ? t('已复制') : hl.label}</span>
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
