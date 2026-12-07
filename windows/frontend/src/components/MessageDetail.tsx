import React, { useEffect, useRef, useState } from 'react';
import {
  Reply, ReplyAll, Forward, Archive, Star, MailOpen, Trash2,
  ExternalLink, Maximize2, Minimize2, FileText, Download, FileDown, Printer, ShieldCheck,
  Copy, Check, ChevronUp, ChevronDown, Send, Tag, StickyNote, Clock,
  MoreHorizontal, Search, X, ZoomIn, ZoomOut, Edit3, Paperclip,
} from 'lucide-react';
import {
  CorrespondenceResult, MailAccount, MailMessage, MessageDetailResult, SmartHighlight,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';

interface MessageDetailProps {
  detail: MessageDetailResult | null;
  account?: MailAccount;
  isDark: boolean;
  focusMode: boolean;
  onToggleFocus: () => void;
  onReply: (msg: MailMessage, replyAll: boolean) => void;
  onForward: (msg: MailMessage) => void;
  onResumeDraft?: (msg: MailMessage) => void;
  onArchive: (msg: MailMessage) => void;
  onDelete: (msg: MailMessage) => void;
  onToggleStar: (msg: MailMessage) => void;
  onToggleRead: (msg: MailMessage) => void;
  onOpenStandalone: (msg: MailMessage) => void;
  onCopyHighlight: (val: string, label: string) => void;
  onSaveAttachment: (attachmentId: string) => void;
  onSaveAllAttachments?: (messageId: string) => void;
  onExportEML?: (messageId: string) => void;
  onQuickReplySend: (msg: MailMessage, replyText: string) => Promise<void>;
  onUpdateMeta: (msgId: string, label: string, note: string, snoozeISO: string) => Promise<void>;
  onJumpToMessage: (msg: MailMessage) => void;
}

const ZOOM_STORAGE_KEY = 'unimail.readerZoom';

export const MessageDetail: React.FC<MessageDetailProps> = React.memo(({
  detail,
  account,
  isDark,
  focusMode,
  onToggleFocus,
  onReply,
  onForward,
  onResumeDraft,
  onArchive,
  onDelete,
  onToggleStar,
  onToggleRead,
  onOpenStandalone,
  onCopyHighlight,
  onSaveAttachment,
  onSaveAllAttachments,
  onExportEML,
  onQuickReplySend,
  onUpdateMeta,
  onJumpToMessage,
}) => {
  const { t, tr, locale } = useI18n();
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const [quickReply, setQuickReply] = useState('');
  const [sendingQuick, setSendingQuick] = useState(false);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [drawerTab, setDrawerTab] = useState<'subject' | 'sender'>('subject');
  const [correspondence, setCorrespondence] = useState<CorrespondenceResult | null>(null);
  const [showMetaEditor, setShowMetaEditor] = useState(false);
  const [metaLabel, setMetaLabel] = useState('');
  const [metaNote, setMetaNote] = useState('');
  const [metaSnooze, setMetaSnooze] = useState('');
  const [showFindBar, setShowFindBar] = useState(false);
  const [findText, setFindText] = useState('');
  const [iframeHeight, setIframeHeight] = useState(420);
  const [readerZoom, setReaderZoom] = useState<number>(() => {
    try {
      const n = Number(localStorage.getItem(ZOOM_STORAGE_KEY));
      if (Number.isFinite(n) && n >= 80 && n <= 160) return n;
    } catch {
      // ignore
    }
    return 100;
  });
  const iframeRef = useRef<HTMLIFrameElement>(null);
  const resizeObserverRef = useRef<ResizeObserver | null>(null);
  const resizeRafRef = useRef<number | null>(null);

  const adjustZoom = (next: number) => {
    const clamped = Math.min(160, Math.max(80, next));
    setReaderZoom(clamped);
    try {
      localStorage.setItem(ZOOM_STORAGE_KEY, String(clamped));
    } catch {
      // ignore
    }
  };

  useEffect(() => {
    setDrawerOpen(false);
    setCorrespondence(null);
    setShowMetaEditor(false);
    setShowFindBar(false);
    setFindText('');
    setQuickReply('');
    setIframeHeight(420);
    if (detail) {
      setMetaLabel(detail.message.label ?? '');
      setMetaNote(detail.message.note ?? '');
      setMetaSnooze(detail.message.snoozeUntil ? detail.message.snoozeUntil.slice(0, 16) : '');
    }
    return () => {
      resizeObserverRef.current?.disconnect();
      resizeObserverRef.current = null;
      if (resizeRafRef.current != null) {
        cancelAnimationFrame(resizeRafRef.current);
        resizeRafRef.current = null;
      }
    };
  }, [detail?.message.id]);

  // Ctrl+Alt+F opens In-Email Find; Ctrl+=/Ctrl+-/Ctrl+0 adjusts reader zoom
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const mod = e.ctrlKey || e.metaKey;
      if (mod && e.altKey && e.key.toLowerCase() === 'f') {
        e.preventDefault();
        setShowFindBar((v) => !v);
      } else if (mod && (e.key === '=' || e.key === '+')) {
        e.preventDefault();
        setReaderZoom((z) => {
          const n = Math.min(160, z + 10);
          try { localStorage.setItem(ZOOM_STORAGE_KEY, String(n)); } catch {}
          return n;
        });
      } else if (mod && e.key === '-') {
        e.preventDefault();
        setReaderZoom((z) => {
          const n = Math.max(80, z - 10);
          try { localStorage.setItem(ZOOM_STORAGE_KEY, String(n)); } catch {}
          return n;
        });
      } else if (mod && e.key === '0') {
        e.preventDefault();
        adjustZoom(100);
      } else if (mod && e.key.toLowerCase() === 'p' && detail) {
        e.preventDefault();
        printCurrentEmail();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [detail]);

  const printCurrentEmail = () => {
    if (!detail) return;
    const m = detail.message;
    const esc = (s: string) =>
      s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    const bodyHtml = detail.preparedHtml
      ? detail.preparedHtml
      : `<pre style="white-space:pre-wrap;font-family:inherit;line-height:1.7;">${esc(m.textBody || m.snippet || '')}</pre>`;
    const fromLine = m.from.name ? `${m.from.name} <${m.from.address}>` : m.from.address;
    const toLine = m.to.map((r) => (r.name ? `${r.name} <${r.address}>` : r.address)).join(', ');
    const frame = document.createElement('iframe');
    frame.style.position = 'fixed';
    frame.style.right = '0';
    frame.style.bottom = '0';
    frame.style.width = '0';
    frame.style.height = '0';
    frame.style.border = '0';
    document.body.appendChild(frame);
    const doc = frame.contentDocument;
    if (doc) {
      doc.open();
      doc.write(`<!DOCTYPE html><html><head><meta charset="utf-8"><title>${esc(m.subject)}</title><style>
        body{font-family:"Segoe UI","Microsoft YaHei UI",sans-serif;color:#111;margin:28px;font-size:13.5px;line-height:1.65;}
        h1{font-size:20px;margin:0 0 12px 0;}
        .meta{color:#555;font-size:12px;border-bottom:1px solid #ddd;padding-bottom:10px;margin-bottom:18px;}
        img{max-width:100%;height:auto;}
      </style></head><body>
        <h1>${esc(m.subject)}</h1>
        <div class="meta">
          <div><b>From:</b> ${esc(fromLine)}</div>
          ${toLine ? `<div><b>To:</b> ${esc(toLine)}</div>` : ''}
          <div><b>Date:</b> ${esc(new Date(m.date).toLocaleString())}</div>
        </div>
        <div>${bodyHtml}</div>
      </body></html>`);
      doc.close();
      setTimeout(() => {
        try {
          frame.contentWindow?.focus();
          frame.contentWindow?.print();
        } finally {
          setTimeout(() => frame.remove(), 1200);
        }
      }, 150);
    } else {
      frame.remove();
    }
  };

  const syncIframeHeight = () => {
    if (resizeRafRef.current != null) return;
    resizeRafRef.current = requestAnimationFrame(() => {
      resizeRafRef.current = null;
      const frame = iframeRef.current;
      if (!frame) return;
      try {
        const doc = frame.contentDocument;
        if (!doc || !doc.body) return;
        // Measure body height only (avoid documentElement.scrollHeight infinite growth loop with height:100% emails)
        const rawH = Math.max(doc.body.scrollHeight, Math.ceil(doc.body.getBoundingClientRect().height), 360);
        const clamped = Math.min(24000, rawH + 24);
        setIframeHeight((prev) => (Math.abs(prev - clamped) <= 3 ? prev : clamped));
      } catch {
        // ignore
      }
    });
  };

  const attachIframeBehaviors = () => {
    syncIframeHeight();
    const frame = iframeRef.current;
    if (!frame) return;
    try {
      const doc = frame.contentDocument;
      if (!doc || !doc.body) return;

      // 1. Intercept external links and open via native Win32 ShellExecuteW
      doc.addEventListener('click', (ev) => {
        const anchor = (ev.target as HTMLElement | null)?.closest('a');
        if (!anchor) return;
        const href = anchor.getAttribute('href') || '';
        if (/^(https?:|mailto:)/i.test(href)) {
          ev.preventDefault();
          void api.openExternalURL(href).catch(() => {
            window.open(href, '_blank', 'noopener,noreferrer');
          });
        }
      });

      // 2. Observe dynamic layout & lazy image resizing so nothing is ever clipped
      resizeObserverRef.current?.disconnect();
      const ro = new ResizeObserver(() => syncIframeHeight());
      ro.observe(doc.body);
      resizeObserverRef.current = ro;

      const imgs = doc.querySelectorAll('img');
      imgs.forEach((img) => {
        if (!img.complete) {
          img.addEventListener('load', syncIframeHeight, { once: true });
          img.addEventListener('error', syncIframeHeight, { once: true });
        }
      });
    } catch {
      // ignore cross-origin restrictions
    }
    setTimeout(syncIframeHeight, 120);
    setTimeout(syncIframeHeight, 500);
  };

  const loadDrawer = async (tab: 'subject' | 'sender') => {
    setDrawerTab(tab);
    if (!drawerOpen) setDrawerOpen(true);
    if (detail && !correspondence) {
      try {
        const res = await api.getCorrespondence(detail.message.id);
        setCorrespondence(res);
      } catch {
        setCorrespondence({ sameSubject: [], sameSender: [] });
      }
    }
  };

  if (!detail) {
    return (
      <section className="detail-pane" style={{ alignItems: 'center', justifyContent: 'center', color: 'var(--ink-3)' }}>
        <div style={{ textAlign: 'center', maxWidth: 360 }}>
          <div style={{ fontSize: 15, fontWeight: 600, color: 'var(--ink-2)', marginBottom: 6 }}>{t('选择一封邮件开始阅读')}</div>
          <div style={{ fontSize: 12.2 }}>{t('双击邮件可在独立窗口对照阅读 · 按 Ctrl+K 呼出命令面板')}</div>
        </div>
      </section>
    );
  }

  const msg = detail.message;
  const accColor = account ? ACCOUNT_COLOR_HEX[account.color] ?? '#0071e3' : '#0071e3';
  const senderDisplay = msg.from.name || msg.from.address;
  const regularAttachments = (msg.attachments ?? []).filter((a) => !a.isInline);
  const formattedDate = new Date(msg.date).toLocaleString(locale, {
    year: 'numeric', month: 'long', day: 'numeric', hour: '2-digit', minute: '2-digit', hour12: false,
  });

  const handleCopy = (hl: SmartHighlight) => {
    onCopyHighlight(hl.copyValue, hl.label);
    setCopiedId(hl.id);
    setTimeout(() => setCopiedId((cur) => (cur === hl.id ? null : cur)), 1500);
  };

  const submitQuickReply = async () => {
    if (!quickReply.trim() || sendingQuick) return;
    setSendingQuick(true);
    try {
      await onQuickReplySend(msg, quickReply.trim());
      setQuickReply('');
    } finally {
      setSendingQuick(false);
    }
  };

  const saveMeta = async () => {
    const iso = metaSnooze ? new Date(metaSnooze).toISOString() : '';
    await onUpdateMeta(msg.id, metaLabel.trim(), metaNote.trim(), iso);
    setShowMetaEditor(false);
  };

  const hasExplicitBg = /bgcolor\s*=|background(?:-color)?\s*:\s*(?:#fff|white|rgb\(255)/i.test(detail.preparedHtml);
  const textColor = isDark && !hasExplicitBg ? '#f3f4f8' : '#1d1d1f';
  const bodyBg = hasExplicitBg ? '#ffffff' : 'transparent';

  let renderedHTML = detail.preparedHtml;
  if (showFindBar && findText.trim() && renderedHTML) {
    const escaped = findText.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    renderedHTML = renderedHTML.replace(
      new RegExp(`(?![^<]*>)(${escaped})`, 'gi'),
      '<mark style="background:#fde047;color:#111;border-radius:3px;padding:0 2px;">$1</mark>',
    );
  }

  const fontPx = ((14.5 * readerZoom) / 100).toFixed(1);
  const iframeDoc = renderedHTML
    ? `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
        html,body{margin:0;padding:${hasExplicitBg ? '14px' : '2px 0'};background:${bodyBg};color:${textColor};font-family:"Segoe UI Variable","Segoe UI","Microsoft YaHei UI",-apple-system,sans-serif;font-size:${fontPx}px;line-height:1.72;word-break:break-word;overflow-x:auto;overflow-y:hidden;}
        img{max-width:100%;height:auto;}
        a{color:${isDark && !hasExplicitBg ? '#4fa8ff' : '#0071e3'};cursor:pointer;}
        table{border-collapse:collapse;}
        blockquote{border-left:3px solid ${isDark && !hasExplicitBg ? 'rgba(255,255,255,0.22)' : '#d0d7de'};margin:8px 0;padding:2px 0 2px 12px;opacity:0.86;}
        code{font-family:ui-monospace,Consolas,monospace;background:${isDark && !hasExplicitBg ? 'rgba(255,255,255,0.1)' : 'rgba(0,0,0,0.06)'};padding:1px 5px;border-radius:4px;font-size:0.9em;}
      </style></head><body>${renderedHTML}</body></html>`
    : '';

  const drawerItems =
    drawerTab === 'subject' ? correspondence?.sameSubject ?? [] : correspondence?.sameSender ?? [];
  const sep = tr('、', ', ', '、');

  return (
    <section className="detail-pane">
      {/* Top Reader Toolbar */}
      <div className="reader-toolbar">
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          {msg.folderRole === 'drafts' && onResumeDraft && (
            <button type="button" className="btn btn-primary" style={{ padding: '4px 11px', fontSize: 12 }} onClick={() => onResumeDraft(msg)}>
              <Edit3 size={13} /> <span>{tr('继续编辑草稿', 'Edit Draft', '下書きを編集')}</span>
            </button>
          )}
          <button type="button" className="pill-action" onClick={() => onReply(msg, false)} title={t('回复 (r / Ctrl+Shift+R)')}>
            <Reply size={13} /> <span>{t('回复')}</span>
          </button>
          <button type="button" className="pill-action" onClick={() => onReply(msg, true)} title={t('全部回复 (a)')}>
            <ReplyAll size={13} /> <span>{t('全部回复')}</span>
          </button>
          <button type="button" className="pill-action" onClick={() => onForward(msg)} title={t('转发 (f / Ctrl+Shift+F)')}>
            <Forward size={13} /> <span>{t('转发')}</span>
          </button>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 3 }}>
          <button type="button" className="btn-icon" onClick={() => onArchive(msg)} title={t('归档 (e / Ctrl+E)')}>
            <Archive size={15} />
          </button>
          <button type="button" className="btn-icon" onClick={() => onToggleStar(msg)} title={t('星标 (s)')}>
            <Star size={15} fill={msg.isStarred ? '#f59e0b' : 'none'} color={msg.isStarred ? '#f59e0b' : 'currentColor'} />
          </button>
          <button type="button" className="btn-icon" onClick={() => onToggleRead(msg)} title={t('切换已读 / 未读 (u)')}>
            <MailOpen size={15} />
          </button>
          <button type="button" className="btn-icon btn-danger" onClick={() => onDelete(msg)} title={t('删除 (Del)')}>
            <Trash2 size={15} />
          </button>
          <button type="button" className="btn-icon" onClick={() => setShowMetaEditor((v) => !v)} title={t('标签 / 备注 / 提醒')}>
            <MoreHorizontal size={15} />
          </button>
          <button type="button" className="btn-icon" onClick={() => setShowFindBar((v) => !v)} title={t('正文查找 (Ctrl+Alt+F)')}>
            <Search size={14} />
          </button>
          <div style={{ width: 1, height: 16, background: 'var(--hairline)', margin: '0 3px' }} />
          <button type="button" className="btn-icon" onClick={() => adjustZoom(readerZoom - 10)} title={tr('缩小正文 (Ctrl+-)', 'Zoom Out (Ctrl+-)', '縮小 (Ctrl+-)')}>
            <ZoomOut size={14} />
          </button>
          {readerZoom !== 100 && (
            <button
              type="button"
              style={{ border: 'none', background: 'transparent', fontSize: 10.5, color: 'var(--ink-2)', padding: '0 3px', fontVariantNumeric: 'tabular-nums' }}
              onClick={() => adjustZoom(100)}
              title={tr('重置缩放 (Ctrl+0)', 'Reset Zoom (Ctrl+0)', 'リセット (Ctrl+0)')}
            >
              {readerZoom}%
            </button>
          )}
          <button type="button" className="btn-icon" onClick={() => adjustZoom(readerZoom + 10)} title={tr('放大正文 (Ctrl+=)', 'Zoom In (Ctrl+=)', '拡大 (Ctrl+=)')}>
            <ZoomIn size={14} />
          </button>
          <div style={{ width: 1, height: 16, background: 'var(--hairline)', margin: '0 3px' }} />
          <button type="button" className="btn-icon" onClick={printCurrentEmail} title={tr('打印 / 导出 PDF (Ctrl+P)', 'Print / Save PDF (Ctrl+P)', '印刷 / PDF 保存 (Ctrl+P)')}>
            <Printer size={14} />
          </button>
          {onExportEML && (
            <button type="button" className="btn-icon" onClick={() => onExportEML(msg.id)} title={tr('导出为 .eml 文件', 'Export as .eml', '.eml として書き出し')}>
              <FileDown size={14} />
            </button>
          )}
          <button type="button" className="btn-icon" onClick={() => onOpenStandalone(msg)} title={t('在独立窗口打开 (Ctrl+Shift+O)')}>
            <ExternalLink size={15} />
          </button>
          <button type="button" className="btn-icon" onClick={onToggleFocus} title={t('专注阅读')}>
            {focusMode ? <Minimize2 size={15} /> : <Maximize2 size={15} />}
          </button>
        </div>
      </div>

      {/* Optional In-Email Find Bar */}
      {showFindBar && (
        <div style={{ padding: '7px 22px', borderBottom: '1px solid var(--hairline)', background: 'var(--bg-surface)', display: 'flex', alignItems: 'center', gap: 8 }}>
          <Search size={13} style={{ color: 'var(--ink-3)' }} />
          <input
            autoFocus
            className="input-field"
            style={{ maxWidth: 280 }}
            placeholder={t('在当前邮件正文中高亮查找...')}
            value={findText}
            onChange={(e) => setFindText(e.target.value)}
          />
          <button type="button" className="btn-icon" onClick={() => { setShowFindBar(false); setFindText(''); }}>
            <X size={14} />
          </button>
        </div>
      )}

      {/* Optional Label/Note/Snooze Bar */}
      {showMetaEditor && (
        <div style={{ padding: '9px 22px', borderBottom: '1px solid var(--hairline)', background: 'var(--bg-surface)', display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'center' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <Tag size={13} />
            <input className="input-field" style={{ width: 130 }} placeholder={t('标签（如 今日必看）')} value={metaLabel} onChange={(e) => setMetaLabel(e.target.value)} />
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, flex: 1, minWidth: 160 }}>
            <StickyNote size={13} />
            <input className="input-field" placeholder={t('私人备注...')} value={metaNote} onChange={(e) => setMetaNote(e.target.value)} />
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <Clock size={13} />
            <input type="datetime-local" className="input-field" style={{ width: 175 }} value={metaSnooze} onChange={(e) => setMetaSnooze(e.target.value)} />
          </div>
          <button type="button" className="btn btn-primary" onClick={saveMeta}>{t('保存')}</button>
        </div>
      )}

      {/* Seamless Full-Height Reader Scroll Area */}
      <div className="reader-scroll">
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 6, fontSize: 12, color: 'var(--ink-3)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
            <span style={{ width: 6.5, height: 6.5, borderRadius: '50%', background: accColor }} />
            <span style={{ fontWeight: 500, color: 'var(--ink-2)' }}>{account?.displayName ?? t('邮箱账号')}</span>
            <span>·</span>
            <span>{account?.emailAddress}</span>
          </div>
          <span>{formattedDate}</span>
        </div>

        <h1 className="reader-subject">{msg.subject}</h1>

        {/* Smart Highlight Copy Pills & Privacy Shield */}
        {((msg.highlights && msg.highlights.length > 0) || detail.blockedTrackerCount > 0 || msg.label || msg.note) && (
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 12 }}>
            {msg.highlights?.map((hl) => {
              const cls =
                copiedId === hl.id
                  ? 'copied'
                  : hl.kind === 'verificationCode'
                    ? 'otp'
                    : hl.kind === 'trackingNumber'
                      ? 'track'
                      : 'amount';
              return (
                <button key={hl.id} type="button" className={`smart-pill ${cls}`} onClick={() => handleCopy(hl)}>
                  {copiedId === hl.id ? <Check size={12} /> : <Copy size={12} />}
                  <span>
                    {copiedId === hl.id
                      ? tr(`已复制 ${hl.copyValue}`, `Copied ${hl.copyValue}`, `${hl.copyValue} をコピー済`)
                      : hl.label}
                  </span>
                </button>
              );
            })}
            {detail.blockedTrackerCount > 0 && (
              <span className="smart-pill amount">
                <ShieldCheck size={12} />{' '}
                {tr(
                  `已拦截 ${detail.blockedTrackerCount} 个追踪像素`,
                  `Blocked ${detail.blockedTrackerCount} tracker${detail.blockedTrackerCount === 1 ? '' : 's'}`,
                  `${detail.blockedTrackerCount} 件のトラッカーを遮断`,
                )}
              </span>
            )}
            {msg.label && (
              <span className="acct-pill" style={{ background: 'rgba(139,92,246,0.14)', color: '#8b5cf6', padding: '3px 9px', fontSize: 11.5 }}>
                {tr(`标签：${msg.label}`, `Label: ${msg.label}`, `ラベル：${msg.label}`)}
              </span>
            )}
            {msg.note && (
              <span className="acct-pill" style={{ background: 'rgba(245,158,11,0.14)', color: '#d97706', padding: '3px 9px', fontSize: 11.5 }}>
                {tr(`备注：${msg.note}`, `Note: ${msg.note}`, `メモ：${msg.note}`)}
              </span>
            )}
          </div>
        )}

        {/* Sender Metadata */}
        <div className="reader-sender-card">
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, minWidth: 0 }}>
            <div className="avatar-circle" style={{ background: `${accColor}1f`, color: accColor }}>
              {senderDisplay.slice(0, 1).toUpperCase()}
            </div>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontWeight: 600, fontSize: 13.5 }}>
                {senderDisplay}{' '}
                <span style={{ fontWeight: 400, fontSize: 12, color: 'var(--ink-3)' }}>&lt;{msg.from.address}&gt;</span>
              </div>
              <div style={{ fontSize: 12, color: 'var(--ink-2)', marginTop: 1 }}>
                {tr('收件人：', 'To: ', '宛先：')}
                {msg.to.map((r) => r.name || r.address).join(sep) || t('我')}
                {msg.cc.length > 0 && ` · ${tr('抄送：', 'Cc: ', 'Cc：')}${msg.cc.map((c) => c.name || c.address).join(sep)}`}
              </div>
            </div>
          </div>
        </div>

        {/* Attachments Cards */}
        {regularAttachments.length > 0 && (
          <div style={{ marginBottom: 16 }}>
            {regularAttachments.length >= 2 && onSaveAllAttachments && (
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 7, fontSize: 12, color: 'var(--ink-2)' }}>
                <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5, fontWeight: 500 }}>
                  <Paperclip size={12.5} />
                  {tr(`共 ${regularAttachments.length} 个附件`, `${regularAttachments.length} Attachments`, `添付ファイル ${regularAttachments.length} 件`)}
                </span>
                <button
                  type="button"
                  className="pill-action"
                  style={{ padding: '2px 9px', fontSize: 11.5 }}
                  onClick={() => onSaveAllAttachments(msg.id)}
                >
                  <Download size={12} />
                  <span>{tr('全部保存', 'Save All', 'すべて保存')}</span>
                </button>
              </div>
            )}
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {regularAttachments.map((att) => (
                <button key={att.id} type="button" className="att-card" onClick={() => onSaveAttachment(att.id)}>
                  <FileText size={16} color={accColor} />
                  <div>
                    <div style={{ fontSize: 12.5, fontWeight: 600 }}>{att.filename}</div>
                    <div style={{ fontSize: 11, color: 'var(--ink-3)' }}>
                      {att.size < 1024 ? `${att.size} bytes` : `${(att.size / 1024).toFixed(1)} KB`}
                    </div>
                  </div>
                  <Download size={14} style={{ color: 'var(--ink-2)', marginLeft: 4 }} />
                </button>
              ))}
            </div>
          </div>
        )}

        {/* Full-Height Seamless Email Body */}
        <div className="reader-body-stage">
          {iframeDoc ? (
            <iframe
              ref={iframeRef}
              title={t('邮件正文')}
              className="reader-iframe"
              style={{
                height: `${iframeHeight}px`,
                borderRadius: hasExplicitBg ? 10 : 0,
              }}
              sandbox="allow-same-origin allow-popups allow-popups-to-escape-sandbox"
              srcDoc={iframeDoc}
              onLoad={attachIframeBehaviors}
            />
          ) : (
            <div style={{ whiteSpace: 'pre-wrap', fontSize: `${fontPx}px`, lineHeight: 1.75, color: 'var(--ink)' }}>
              {msg.textBody || msg.snippet}
            </div>
          )}
        </div>
      </div>

      {/* Collapsible Correspondence History Drawer */}
      <div className="correspondence-drawer">
        <div style={{ padding: '5px 22px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', fontSize: 11.5 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <button
              type="button"
              className={`filter-chip ${drawerOpen && drawerTab === 'subject' ? 'active' : ''}`}
              onClick={() => loadDrawer('subject')}
            >
              {tr(`同主题 (${detail.sameSubjectCount})`, `Same Thread (${detail.sameSubjectCount})`, `同じ件名 (${detail.sameSubjectCount})`)}
            </button>
            <button
              type="button"
              className={`filter-chip ${drawerOpen && drawerTab === 'sender' ? 'active' : ''}`}
              onClick={() => loadDrawer('sender')}
            >
              {tr(`与此人往来 (${detail.sameSenderCount})`, `With Sender (${detail.sameSenderCount})`, `この相手との履歴 (${detail.sameSenderCount})`)}
            </button>
          </div>
          <button
            type="button"
            className="btn-icon"
            style={{ width: 22, height: 22 }}
            onClick={() => (drawerOpen ? setDrawerOpen(false) : loadDrawer(drawerTab))}
          >
            {drawerOpen ? <ChevronDown size={13} /> : <ChevronUp size={13} />}
          </button>
        </div>

        {drawerOpen && (
          <div style={{ maxHeight: 155, overflowY: 'auto', padding: '0 22px 10px', display: 'flex', flexDirection: 'column', gap: 4 }}>
            {drawerItems.length === 0 ? (
              <div style={{ fontSize: 12, color: 'var(--ink-3)', padding: '6px 0' }}>{t('暂无更多往来邮件')}</div>
            ) : (
              drawerItems.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => onJumpToMessage(item)}
                  style={{
                    border: '1px solid var(--hairline)',
                    borderRadius: 7,
                    padding: '5px 10px',
                    background: item.id === msg.id ? 'var(--accent-soft)' : 'var(--bg-surface)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 12,
                    fontSize: 12,
                    textAlign: 'left',
                  }}
                >
                  <span style={{ fontWeight: item.id === msg.id ? 700 : 500, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                    {item.from.name || item.from.address} · {item.subject}
                  </span>
                  <span style={{ color: 'var(--ink-3)', flexShrink: 0, fontSize: 11 }}>
                    {new Date(item.date).toLocaleDateString(locale)}
                  </span>
                </button>
              ))
            )}
          </div>
        )}
      </div>

      {/* Quick Reply Bar */}
      <div className="quick-reply-footer">
        <div className="quick-reply-row">
          <input
            id="unimail-quick-reply"
            type="text"
            className="quick-reply-input"
            placeholder={tr(
              `快速回复 ${senderDisplay}... (Ctrl+Enter 发送)`,
              `Quick reply to ${senderDisplay}… (Ctrl+Enter to send)`,
              `${senderDisplay} にクイック返信… (Ctrl+Enter で送信)`,
            )}
            value={quickReply}
            onChange={(e) => setQuickReply(e.target.value)}
            onKeyDown={(e) => {
              if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
                e.preventDefault();
                void submitQuickReply();
              }
            }}
          />
          <button
            type="button"
            className="btn-icon"
            title={t('展开到完整写信窗口')}
            onClick={() => onReply(msg, false)}
          >
            <Maximize2 size={14} />
          </button>
          <button
            type="button"
            className="btn btn-primary"
            style={{ padding: '7px 14px' }}
            disabled={!quickReply.trim() || sendingQuick}
            onClick={() => void submitQuickReply()}
          >
            <Send size={13} />
            <span>{sendingQuick ? t('发送中') : t('发送')}</span>
          </button>
        </div>
        <div className="quick-reply-meta">
          <span>
            {tr('发件身份：', 'From: ', '差出人：')}
            {account?.displayName ?? t('默认账号')} ({account?.emailAddress})
          </span>
          <span>{t('Ctrl+Enter 发送 · e 归档 · 双击独立窗口')}</span>
        </div>
      </div>
    </section>
  );
});
