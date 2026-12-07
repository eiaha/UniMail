import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Reply, ReplyAll, Forward, Archive, Star, MailOpen, Trash2,
  ExternalLink, Maximize2, Minimize2, FileText, Download, FileDown, Printer, ShieldCheck,
  Copy, Check, ChevronUp, ChevronDown, Send, Tag, StickyNote, Clock,
  MoreHorizontal, Search, X, ZoomIn, ZoomOut, Edit3, Paperclip,
  Sun, Moon, MailX, Image as ImageIcon, Eye, Code2,
} from 'lucide-react';
import {
  AttachmentPreviewResult, CorrespondenceResult, MailAccount, MailMessage, MessageDetailResult, SmartHighlight,
} from '../types/mail';
import { ACCOUNT_COLOR_HEX } from '../themes/themes';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';
import { isSafeExternalUrl, sanitizeEmailHtml } from '../utils/sanitizeHtml';

interface MessageDetailProps {
  detail: MessageDetailResult | null;
  loadingDetail?: boolean;
  previewHeader?: MailMessage | null;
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
  onLoadRemoteImages?: (messageId: string) => void;
  onQuickReplySend: (msg: MailMessage, replyText: string) => Promise<void>;
  onUpdateMeta: (msgId: string, label: string, note: string, snoozeISO: string) => Promise<void>;
  onJumpToMessage: (msg: MailMessage) => void;
}

const ZOOM_STORAGE_KEY = 'unimail.readerZoom';

function toLocalDateTimeInput(iso?: string): string {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function applyIframeFindHighlights(doc: Document, term: string): void {
  if (!doc.body) return;
  // 1. Cleanly unwrap any previous highlight marks
  const prevMarks = doc.querySelectorAll('mark[data-unimail-find]');
  prevMarks.forEach((mark) => {
    const parent = mark.parentNode;
    if (!parent) return;
    parent.replaceChild(doc.createTextNode(mark.textContent || ''), mark);
    parent.normalize();
  });

  const q = term.trim();
  if (!q) return;
  const qLower = q.toLowerCase();
  const qLen = q.length;

  // 2. Walk text nodes only (skipping STYLE/SCRIPT/NOSCRIPT/MARK)
  const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT, {
    acceptNode(node: Node): number {
      const parent = node.parentElement;
      if (!parent) return NodeFilter.FILTER_REJECT;
      const tag = parent.tagName;
      if (tag === 'STYLE' || tag === 'SCRIPT' || tag === 'NOSCRIPT' || tag === 'MARK') {
        return NodeFilter.FILTER_REJECT;
      }
      const val = node.nodeValue;
      if (!val || !val.toLowerCase().includes(qLower)) {
        return NodeFilter.FILTER_SKIP;
      }
      return NodeFilter.FILTER_ACCEPT;
    },
  });

  const matchingNodes: Text[] = [];
  let cur: Node | null = walker.nextNode();
  while (cur) {
    matchingNodes.push(cur as Text);
    cur = walker.nextNode();
  }

  let firstMark: HTMLElement | null = null;
  for (const textNode of matchingNodes) {
    const text = textNode.nodeValue || '';
    const lower = text.toLowerCase();
    const frag = doc.createDocumentFragment();
    let lastIdx = 0;
    let idx = lower.indexOf(qLower, lastIdx);
    while (idx !== -1) {
      if (idx > lastIdx) {
        frag.appendChild(doc.createTextNode(text.slice(lastIdx, idx)));
      }
      const mark = doc.createElement('mark');
      mark.setAttribute('data-unimail-find', '1');
      mark.style.background = '#fde047';
      mark.style.color = '#111';
      mark.style.borderRadius = '3px';
      mark.style.padding = '0 2px';
      mark.textContent = text.slice(idx, idx + qLen);
      if (!firstMark) firstMark = mark;
      frag.appendChild(mark);
      lastIdx = idx + qLen;
      idx = lower.indexOf(qLower, lastIdx);
    }
    if (lastIdx < text.length) {
      frag.appendChild(doc.createTextNode(text.slice(lastIdx)));
    }
    textNode.parentNode?.replaceChild(frag, textNode);
  }
  if (firstMark) {
    firstMark.scrollIntoView({ block: 'nearest' });
  }
}

function renderHighlightedPlainText(text: string, term: string): React.ReactNode {
  const q = term.trim();
  if (!q) return text;
  const qLower = q.toLowerCase();
  const lower = text.toLowerCase();
  const parts: React.ReactNode[] = [];
  let lastIdx = 0;
  let idx = lower.indexOf(qLower, lastIdx);
  let key = 0;
  while (idx !== -1) {
    if (idx > lastIdx) parts.push(text.slice(lastIdx, idx));
    parts.push(
      <mark key={key++} style={{ background: '#fde047', color: '#111', borderRadius: 3, padding: '0 2px' }}>
        {text.slice(idx, idx + q.length)}
      </mark>,
    );
    lastIdx = idx + q.length;
    idx = lower.indexOf(qLower, lastIdx);
  }
  if (lastIdx < text.length) parts.push(text.slice(lastIdx));
  return parts;
}

export const MessageDetail: React.FC<MessageDetailProps> = React.memo(({
  detail,
  loadingDetail,
  previewHeader,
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
  onLoadRemoteImages,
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
  const [paperMode, setPaperMode] = useState<'auto' | 'light' | 'dark'>('auto');
  const [unsubConfirmUrl, setUnsubConfirmUrl] = useState<string | null>(null);
  const [showTechHeaders, setShowTechHeaders] = useState(false);
  const [previewAtt, setPreviewAtt] = useState<AttachmentPreviewResult | null>(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [previewZoom, setPreviewZoom] = useState(100);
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
  const boundDocsRef = useRef<WeakSet<Document>>(new WeakSet());
  const currentMsgIdRef = useRef<string | null>(null);
  currentMsgIdRef.current = detail?.message.id ?? null;
  const showFindBarRef = useRef(showFindBar);
  showFindBarRef.current = showFindBar;
  const findTextRef = useRef(findText);
  findTextRef.current = findText;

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
    setPaperMode('auto');
    setUnsubConfirmUrl(null);
    setShowTechHeaders(false);
    setPreviewAtt(null);
    setPreviewLoading(false);
    setIframeHeight(420);
    if (detail) {
      setMetaLabel(detail.message.label ?? '');
      setMetaNote(detail.message.note ?? '');
      setMetaSnooze(toLocalDateTimeInput(detail.message.snoozeUntil));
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

  // Close child modals & Find bar on Escape (capturing so App global shortcuts never fire underneath)
  useEffect(() => {
    if (!previewAtt && !showTechHeaders && !unsubConfirmUrl && !showFindBar) return;
    const onEsc = (e: KeyboardEvent) => {
      if (e.key !== 'Escape') return;
      e.preventDefault();
      e.stopPropagation();
      if (previewAtt) {
        setPreviewAtt(null);
      } else if (showTechHeaders) {
        setShowTechHeaders(false);
      } else if (unsubConfirmUrl) {
        setUnsubConfirmUrl(null);
      } else if (showFindBar) {
        setShowFindBar(false);
        setFindText('');
      }
    };
    window.addEventListener('keydown', onEsc, true);
    return () => window.removeEventListener('keydown', onEsc, true);
  }, [previewAtt, showTechHeaders, unsubConfirmUrl, showFindBar]);

  // Debounced DOM TreeWalker find-in-email highlighting (zero HTML regex mutation or iframe reload)
  useEffect(() => {
    const activeTerm = showFindBar ? findText : '';
    const delay = activeTerm.trim() ? 120 : 0;
    const timer = window.setTimeout(() => {
      const doc = iframeRef.current?.contentDocument;
      if (doc && doc.body) {
        try {
          applyIframeFindHighlights(doc, activeTerm);
        } catch {
          // ignore
        }
      }
    }, delay);
    return () => window.clearTimeout(timer);
  }, [showFindBar, findText, detail?.message.id]);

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
      ? sanitizeEmailHtml(detail.preparedHtml)
      : `<pre style="white-space:pre-wrap;font-family:inherit;line-height:1.7;">${esc(m.textBody || m.snippet || '')}</pre>`;
    const fromLine = m.from.name ? `${m.from.name} <${m.from.address}>` : m.from.address;
    const toLine = m.to.map((r) => (r.name ? `${r.name} <${r.address}>` : r.address)).join(', ');
    const frame = document.createElement('iframe');
    frame.setAttribute('sandbox', 'allow-same-origin allow-modals');
    frame.style.position = 'fixed';
    frame.style.right = '0';
    frame.style.bottom = '0';
    frame.style.width = '0';
    frame.style.height = '0';
    frame.style.border = '0';
    let printed = false;
    const triggerPrint = () => {
      if (printed) return;
      printed = true;
      setTimeout(() => {
        try {
          frame.contentWindow?.focus();
          frame.contentWindow?.print();
        } finally {
          setTimeout(() => frame.remove(), 1200);
        }
      }, 150);
    };
    frame.onload = triggerPrint;
    frame.srcdoc = `<!DOCTYPE html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'; base-uri 'none';"><title>${esc(m.subject)}</title><style>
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
      </body></html>`;
    document.body.appendChild(frame);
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

      // 1. Intercept all link clicks unconditionally; only allowlist https?: / mailto: to ShellExecuteW
      if (!boundDocsRef.current.has(doc)) {
        boundDocsRef.current.add(doc);
        doc.addEventListener('click', (ev) => {
          const anchor = (ev.target as HTMLElement | null)?.closest('a');
          if (!anchor) return;
          ev.preventDefault();
          const href = (anchor.getAttribute('href') || '').trim();
          if (isSafeExternalUrl(href)) {
            void api.openExternalURL(href).catch(() => {
              window.open(href, '_blank', 'noopener,noreferrer');
            });
          }
        });
      }

      // Re-apply active find highlights if Find bar is open when iframe finishes loading
      if (showFindBarRef.current && findTextRef.current.trim()) {
        applyIframeFindHighlights(doc, findTextRef.current);
      }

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
    const msgId = detail?.message.id;
    if (msgId && !correspondence) {
      try {
        const res = await api.getCorrespondence(msgId);
        if (currentMsgIdRef.current === msgId) {
          setCorrespondence(res);
        }
      } catch {
        if (currentMsgIdRef.current === msgId) {
          setCorrespondence({ sameSubject: [], sameSender: [] });
        }
      }
    }
  };

  const openAttachmentPreview = async (attachmentId: string) => {
    if (previewLoading) return;
    const msgId = currentMsgIdRef.current;
    setPreviewLoading(true);
    try {
      const res = await api.getAttachmentPreview(attachmentId);
      if (currentMsgIdRef.current !== msgId) return;
      if (res && (res.kind === 'image' || res.kind === 'text')) {
        setPreviewZoom(100);
        setPreviewAtt(res);
      } else {
        onSaveAttachment(attachmentId);
      }
    } catch {
      if (currentMsgIdRef.current === msgId) {
        onSaveAttachment(attachmentId);
      }
    } finally {
      setPreviewLoading(false);
    }
  };

  const sanitizedHtml = useMemo(
    () => (detail?.preparedHtml ? sanitizeEmailHtml(detail.preparedHtml) : ''),
    [detail?.preparedHtml],
  );

  if (loadingDetail && previewHeader && (!detail || detail.message.id !== previewHeader.id)) {
    const pSender = previewHeader.from.name || previewHeader.from.address;
    const pColor = account ? ACCOUNT_COLOR_HEX[account.color] ?? '#0071e3' : '#0071e3';
    return (
      <section className="detail-pane">
        <div className="reader-toolbar">
          <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>
            {tr('正在加载邮件正文…', 'Loading message body…', 'メール本文を読み込み中…')}
          </div>
        </div>
        <div className="reader-scroll">
          <h1 className="reader-subject">{previewHeader.subject}</h1>
          <div className="reader-sender-card">
            <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
              <div className="avatar-circle" style={{ background: `${pColor}1f`, color: pColor }}>
                {pSender.slice(0, 1).toUpperCase()}
              </div>
              <div>
                <div style={{ fontWeight: 600, fontSize: 13.5 }}>
                  {pSender}{' '}
                  <span style={{ fontWeight: 400, fontSize: 12, color: 'var(--ink-3)' }}>&lt;{previewHeader.from.address}&gt;</span>
                </div>
                <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>
                  {new Date(previewHeader.date).toLocaleString(locale)}
                </div>
              </div>
            </div>
          </div>
          {previewHeader.snippet && (
            <div style={{ fontSize: 13.5, color: 'var(--ink-2)', lineHeight: 1.7, marginBottom: 20 }}>
              {previewHeader.snippet}
            </div>
          )}
          <div style={{ display: 'flex', flexDirection: 'column', gap: 11, maxWidth: 680 }}>
            <div className="skeleton-line" style={{ width: '92%' }} />
            <div className="skeleton-line" style={{ width: '84%' }} />
            <div className="skeleton-line" style={{ width: '76%' }} />
            <div className="skeleton-line" style={{ width: '64%' }} />
            <div className="skeleton-line" style={{ width: '88%', marginTop: 10 }} />
            <div className="skeleton-line" style={{ width: '52%' }} />
          </div>
        </div>
      </section>
    );
  }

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

  const hasExplicitBg = /bgcolor\s*=|background(?:-color)?\s*:\s*(?:#fff|white|rgb\(\s*255)/i.test(sanitizedHtml);
  const hasExplicitDarkText = /(?:^|[;"'\s])color\s*:\s*(?:#[0-5][0-9a-f]{2,5}\b|rgb\(\s*[0-8]?\d\s*,|black\b)/i.test(sanitizedHtml);
  const autoLightPaper = hasExplicitBg || hasExplicitDarkText;
  const useLightPaper = paperMode === 'light' ? true : paperMode === 'dark' ? false : autoLightPaper;
  const textColor = isDark && !useLightPaper ? '#f3f4f8' : '#1d1d1f';
  const bodyBg = useLightPaper ? '#ffffff' : 'transparent';

  const fontPx = ((14.5 * readerZoom) / 100).toFixed(1);
  const forceDarkOverrideCss =
    isDark && paperMode === 'dark'
      ? 'body, table, td, th, div, p, span, li { background-color: transparent !important; color: #f3f4f8 !important; }'
      : '';
  const iframeDoc = sanitizedHtml
    ? `<!DOCTYPE html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'; base-uri 'none';"><style>
        html,body{margin:0;padding:${useLightPaper ? '14px' : '2px 0'};background:${bodyBg};color:${textColor};font-family:"Segoe UI Variable","Segoe UI","Microsoft YaHei UI",-apple-system,sans-serif;font-size:${fontPx}px;line-height:1.72;word-break:break-word;overflow-x:auto;overflow-y:hidden;}
        img{max-width:100%;height:auto;}
        a{color:${isDark && !useLightPaper ? '#4fa8ff' : '#0071e3'};cursor:pointer;}
        table{border-collapse:collapse;}
        blockquote{border-left:3px solid ${isDark && !useLightPaper ? 'rgba(255,255,255,0.22)' : '#d0d7de'};margin:8px 0;padding:2px 0 2px 12px;opacity:0.86;}
        code{font-family:ui-monospace,Consolas,monospace;background:${isDark && !useLightPaper ? 'rgba(255,255,255,0.1)' : 'rgba(0,0,0,0.06)'};padding:1px 5px;border-radius:4px;font-size:0.9em;}
        ${forceDarkOverrideCss}
      </style></head><body>${sanitizedHtml}</body></html>`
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
          {isDark && detail.preparedHtml && (
            <button
              type="button"
              className="btn-icon"
              style={useLightPaper ? { color: '#f59e0b', background: 'rgba(245,158,11,0.14)' } : undefined}
              onClick={() => setPaperMode(useLightPaper ? 'dark' : 'light')}
              title={
                useLightPaper
                  ? tr('切回深色正文阅读', 'Switch to Dark Reading', 'ダーク表示に切替')
                  : tr('以浅色纸面阅读此邮件', 'Read on Light Paper', '白背景で読む')
              }
            >
              {useLightPaper ? <Moon size={14} /> : <Sun size={14} />}
            </button>
          )}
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
          <button type="button" className="btn-icon" onClick={() => setShowTechHeaders(true)} title={tr('查看邮件头与技术信息', 'View Message Headers & Info', 'ヘッダー情報を表示')}>
            <Code2 size={14} />
          </button>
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

        {/* Smart Highlight Copy Pills, Privacy Shield & 1-Click Unsubscribe */}
        {((msg.highlights && msg.highlights.length > 0) || detail.blockedTrackerCount > 0 || detail.unsubscribeUrl || msg.label || msg.note) && (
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
            {detail.unsubscribeUrl && (
              <button
                type="button"
                className="smart-pill"
                style={{
                  background: 'rgba(239,68,68,0.10)',
                  color: '#dc2626',
                  borderColor: 'rgba(239,68,68,0.28)',
                  cursor: 'pointer',
                  fontFamily: 'inherit',
                }}
                onClick={() => setUnsubConfirmUrl(detail.unsubscribeUrl!)}
                title={detail.unsubscribeUrl}
              >
                <MailX size={12} />
                <span>{tr('一键退订', 'Unsubscribe', '配信停止')}</span>
              </button>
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

        {/* Per-Message Blocked Remote Images Bar */}
        {(detail.blockedRemoteImageCount ?? 0) > 0 && onLoadRemoteImages && (
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: 10,
              padding: '7px 12px',
              marginBottom: 12,
              borderRadius: 9,
              background: 'rgba(245,158,11,0.11)',
              border: '1px solid rgba(245,158,11,0.26)',
              fontSize: 12,
              color: 'var(--ink)',
            }}
          >
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 7 }}>
              <ImageIcon size={14} style={{ color: '#d97706', flexShrink: 0 }} />
              <span>
                {tr(
                  `已拦截 ${detail.blockedRemoteImageCount} 张外部远程图片以保护隐私`,
                  `Blocked ${detail.blockedRemoteImageCount} remote image${detail.blockedRemoteImageCount === 1 ? '' : 's'} to protect privacy`,
                  `プライバシー保護のため外部画像 ${detail.blockedRemoteImageCount} 件をブロックしました`,
                )}
              </span>
            </span>
            <button
              type="button"
              className="btn"
              style={{ padding: '3px 10px', fontSize: 11.5, flexShrink: 0 }}
              onClick={() => onLoadRemoteImages(msg.id)}
            >
              {tr('仅本次显示图片', 'Load Images Once', '今回のみ表示')}
            </button>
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
              {regularAttachments.map((att) => {
                const lowerName = att.filename.toLowerCase();
                const isPreviewable =
                  att.mimeType.startsWith('image/') ||
                  att.mimeType.startsWith('text/') ||
                  /\.(png|jpe?g|gif|webp|bmp|svg|txt|md|json|csv|log|xml|ya?ml)$/i.test(lowerName);
                return (
                  <div key={att.id} className="att-card" style={{ padding: '6px 8px 6px 11px' }}>
                    <button
                      type="button"
                      style={{
                        border: 'none',
                        background: 'transparent',
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: 9,
                        textAlign: 'left',
                        padding: 0,
                        color: 'inherit',
                      }}
                      title={
                        isPreviewable
                          ? tr('点击预览附件', 'Click to preview attachment', 'クリックしてプレビュー')
                          : tr('点击保存附件', 'Click to save attachment', 'クリックして保存')
                      }
                      onClick={() => void (isPreviewable ? openAttachmentPreview(att.id) : onSaveAttachment(att.id))}
                    >
                      {att.mimeType.startsWith('image/') ? <ImageIcon size={16} color={accColor} /> : <FileText size={16} color={accColor} />}
                      <div>
                        <div style={{ fontSize: 12.5, fontWeight: 600 }}>{att.filename}</div>
                        <div style={{ fontSize: 11, color: 'var(--ink-3)', display: 'flex', alignItems: 'center', gap: 6 }}>
                          <span>{att.size < 1024 ? `${att.size} bytes` : `${(att.size / 1024).toFixed(1)} KB`}</span>
                          {isPreviewable && (
                            <span style={{ color: 'var(--accent)', display: 'inline-flex', alignItems: 'center', gap: 2 }}>
                              <Eye size={10} /> {tr('预览', 'Preview', 'プレビュー')}
                            </span>
                          )}
                        </div>
                      </div>
                    </button>
                    <button
                      type="button"
                      className="btn-icon"
                      style={{ width: 24, height: 24 }}
                      title={tr('保存到本地', 'Save to Disk', '保存')}
                      onClick={(e) => {
                        e.stopPropagation();
                        onSaveAttachment(att.id);
                      }}
                    >
                      <Download size={13.5} style={{ color: 'var(--ink-2)' }} />
                    </button>
                  </div>
                );
              })}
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
                borderRadius: useLightPaper ? 10 : 0,
              }}
              sandbox="allow-same-origin"
              srcDoc={iframeDoc}
              onLoad={attachIframeBehaviors}
            />
          ) : (
            <div style={{ whiteSpace: 'pre-wrap', fontSize: `${fontPx}px`, lineHeight: 1.75, color: 'var(--ink)' }}>
              {showFindBar && findText.trim()
                ? renderHighlightedPlainText(msg.textBody || msg.snippet || '', findText)
                : msg.textBody || msg.snippet}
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

      {/* 1-Click Unsubscribe Confirmation Modal */}
      {unsubConfirmUrl && (
        <div className="modal-backdrop" onClick={() => setUnsubConfirmUrl(null)}>
          <div className="modal-window" style={{ width: 'min(420px, 92vw)', padding: '20px 22px' }} onClick={(e) => e.stopPropagation()}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 15, fontWeight: 700, marginBottom: 8 }}>
              <MailX size={17} color="#dc2626" />
              <span>{tr('确认退订此邮件列表？', 'Unsubscribe from this mailing list?', 'このメールリストから配信停止しますか？')}</span>
            </div>
            <div style={{ fontSize: 12.5, color: 'var(--ink-2)', lineHeight: 1.6, marginBottom: 10 }}>
              {tr(
                '将在系统默认浏览器中打开该发件方提供的退订链接：',
                'This will open the sender-provided unsubscribe page in your browser:',
                'ブラウザで送信元の配信停止ページを開きます：',
              )}
            </div>
            <div
              style={{
                fontSize: 11.5,
                fontFamily: 'ui-monospace, Consolas, monospace',
                background: 'var(--bg-list)',
                border: '1px solid var(--hairline)',
                borderRadius: 7,
                padding: '7px 10px',
                wordBreak: 'break-all',
                color: 'var(--ink-2)',
                maxHeight: 80,
                overflowY: 'auto',
                marginBottom: 16,
              }}
            >
              {unsubConfirmUrl}
            </div>
            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
              <button type="button" className="btn" onClick={() => setUnsubConfirmUrl(null)}>{t('取消')}</button>
              <button
                type="button"
                className="btn btn-primary"
                style={{ background: '#dc2626' }}
                onClick={() => {
                  const target = unsubConfirmUrl;
                  setUnsubConfirmUrl(null);
                  void api.openExternalURL(target).catch(() => window.open(target, '_blank', 'noopener,noreferrer'));
                }}
              >
                {tr('打开退订页面', 'Open Unsubscribe Link', '配信停止を開く')}
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Inline Attachment Preview Lightbox Modal */}
      {previewAtt && (
        <div className="modal-backdrop" onClick={() => setPreviewAtt(null)}>
          <div
            className="modal-window"
            style={{ width: 'min(920px, 94vw)', height: 'min(82vh, 760px)' }}
            onClick={(e) => e.stopPropagation()}
          >
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 }}>
                {previewAtt.kind === 'image' ? <ImageIcon size={15} color="var(--accent)" /> : <FileText size={15} color="var(--accent)" />}
                <strong style={{ fontSize: 13.5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                  {previewAtt.filename}
                </strong>
                <span style={{ fontSize: 11.5, color: 'var(--ink-3)', flexShrink: 0 }}>
                  {previewAtt.size < 1024 ? `${previewAtt.size} B` : `${(previewAtt.size / 1024).toFixed(1)} KB`}
                </span>
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0 }}>
                {previewAtt.kind === 'image' && (
                  <>
                    <button type="button" className="btn-icon" onClick={() => setPreviewZoom((z) => Math.max(50, z - 25))} title={tr('缩小', 'Zoom Out', '縮小')}>
                      <ZoomOut size={14} />
                    </button>
                    <button type="button" className="btn" style={{ padding: '2px 7px', fontSize: 11 }} onClick={() => setPreviewZoom(100)}>
                      {previewZoom}%
                    </button>
                    <button type="button" className="btn-icon" onClick={() => setPreviewZoom((z) => Math.min(250, z + 25))} title={tr('放大', 'Zoom In', '拡大')}>
                      <ZoomIn size={14} />
                    </button>
                  </>
                )}
                <button
                  type="button"
                  className="btn btn-primary"
                  style={{ padding: '4px 11px', fontSize: 12 }}
                  onClick={() => onSaveAttachment(previewAtt.id)}
                >
                  <Download size={13} /> {tr('保存到本地', 'Save', '保存')}
                </button>
                <button type="button" className="btn-icon" onClick={() => setPreviewAtt(null)}>
                  <X size={15} />
                </button>
              </div>
            </div>
            <div
              style={{
                flex: 1,
                overflow: 'auto',
                padding: 20,
                display: 'flex',
                alignItems: previewAtt.kind === 'image' ? 'center' : 'flex-start',
                justifyContent: previewAtt.kind === 'image' ? 'center' : 'flex-start',
                background: previewAtt.kind === 'image' ? 'rgba(0,0,0,0.06)' : 'var(--bg-paper)',
              }}
            >
              {previewAtt.kind === 'image' && previewAtt.dataUrl ? (
                <img
                  src={previewAtt.dataUrl}
                  alt={previewAtt.filename}
                  style={{
                    maxWidth: previewZoom === 100 ? '100%' : 'none',
                    maxHeight: previewZoom === 100 ? '100%' : 'none',
                    width: previewZoom === 100 ? 'auto' : `${previewZoom}%`,
                    objectFit: 'contain',
                    borderRadius: 6,
                    boxShadow: '0 8px 28px rgba(0,0,0,0.18)',
                  }}
                />
              ) : (
                <pre
                  style={{
                    margin: 0,
                    width: '100%',
                    whiteSpace: 'pre-wrap',
                    wordBreak: 'break-word',
                    fontFamily: 'ui-monospace, "Cascadia Code", Consolas, monospace',
                    fontSize: 12.5,
                    lineHeight: 1.65,
                    color: 'var(--ink)',
                    userSelect: 'text',
                  }}
                >
                  {previewAtt.textContent}
                </pre>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Technical Headers & Metadata Modal */}
      {showTechHeaders && (
        <div className="modal-backdrop" onClick={() => setShowTechHeaders(false)}>
          <div className="modal-window" style={{ width: 'min(620px, 92vw)' }} onClick={(e) => e.stopPropagation()}>
            <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
              <strong style={{ display: 'flex', alignItems: 'center', gap: 7, fontSize: 13.5 }}>
                <Code2 size={15} style={{ color: 'var(--accent)' }} />
                {tr('邮件技术信息与头字段', 'Message Headers & Technical Info', 'メールヘッダー情報')}
              </strong>
              <button type="button" className="btn-icon" onClick={() => setShowTechHeaders(false)}>
                <X size={15} />
              </button>
            </div>
            <div style={{ padding: 16, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 10 }}>
              <pre
                style={{
                  margin: 0,
                  padding: 12,
                  borderRadius: 9,
                  background: 'var(--bg-list)',
                  border: '1px solid var(--hairline)',
                  fontFamily: 'ui-monospace, "Cascadia Code", Consolas, monospace',
                  fontSize: 12,
                  lineHeight: 1.65,
                  whiteSpace: 'pre-wrap',
                  wordBreak: 'break-all',
                  userSelect: 'text',
                  color: 'var(--ink)',
                }}
              >
{[
  `Subject: ${msg.subject}`,
  `From: ${msg.from.name ? `${msg.from.name} <${msg.from.address}>` : msg.from.address}`,
  `To: ${msg.to.map((r) => (r.name ? `${r.name} <${r.address}>` : r.address)).join(', ') || '-'}`,
  msg.cc.length > 0 ? `Cc: ${msg.cc.map((r) => (r.name ? `${r.name} <${r.address}>` : r.address)).join(', ')}` : null,
  `Date: ${msg.date}`,
  `Message-ID: ${msg.messageIdHeader || '-'}`,
  msg.inReplyTo ? `In-Reply-To: ${msg.inReplyTo}` : null,
  msg.references ? `References: ${msg.references}` : null,
  `Folder: ${msg.folderRole} (${msg.folderId})`,
  `IMAP UID: ${msg.uid}`,
  `Size: ${msg.size} bytes`,
  `Body Loaded: ${msg.isBodyLoaded ? 'Yes' : 'Header-Only'}`,
  detail.unsubscribeUrl ? `Unsubscribe-URL: ${detail.unsubscribeUrl}` : null,
].filter(Boolean).join('\n')}
              </pre>
              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8 }}>
                <button
                  type="button"
                  className="btn"
                  onClick={() => {
                    const summary = `Subject: ${msg.subject}\nFrom: ${msg.from.address}\nDate: ${msg.date}\nMessage-ID: ${msg.messageIdHeader || '-'}\nIMAP UID: ${msg.uid}`;
                    onCopyHighlight(summary, tr('邮件技术信息', 'Headers', 'ヘッダー情報'));
                  }}
                >
                  <Copy size={13} /> {tr('复制头信息', 'Copy Headers', 'コピー')}
                </button>
                <button type="button" className="btn btn-primary" onClick={() => setShowTechHeaders(false)}>
                  {t('完成')}
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </section>
  );
});
