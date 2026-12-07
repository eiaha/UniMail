import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  X, Send, Paperclip, FileCode2, Save, Trash2, Bold, Italic, Underline,
  Strikethrough, List, ListOrdered, Link2, Quote, Table2, RemoveFormatting,
  Palette, AlertTriangle, UploadCloud, Check, Star,
} from 'lucide-react';
import {
  ComposeDraftInit, ContactSummary, EmailAddress, MailAccount, MailTemplate, OutgoingAttachment, SendEmailRequest,
} from '../types/mail';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';
import { isSafeExternalUrl, sanitizeEmailHtml } from '../utils/sanitizeHtml';

interface ComposeModalProps {
  init: ComposeDraftInit;
  accounts: MailAccount[];
  templates: MailTemplate[];
  contacts?: ContactSummary[];
  undoSendDelay: number;
  onClose: () => void;
  onSent: (msg: string) => void;
  onQueueSend: (req: SendEmailRequest, reopenDraft: ComposeDraftInit) => void;
}

const emailRe = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const attachHintRe = /(附件|见附|附档|attached|attachment|attachments|enclosed|添付)/i;

function plainToInitialHTML(text: string): string {
  if (!text) return '';
  const escaped = text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
  return escaped.replace(/\n/g, '<br>');
}

const TokenInput: React.FC<{
  label: string;
  tokens: EmailAddress[];
  contacts: ContactSummary[];
  onChange: (next: EmailAddress[]) => void;
  placeholder?: string;
  flushRef?: React.MutableRefObject<(() => EmailAddress[]) | null>;
}> = ({ label, tokens, contacts, onChange, placeholder, flushRef }) => {
  const [draft, setDraft] = useState('');
  const [focused, setFocused] = useState(false);
  const [dismissedAc, setDismissedAc] = useState(false);
  const [activeIdx, setActiveIdx] = useState(0);

  const suggestions = useMemo(() => {
    const q = draft.trim().toLowerCase();
    if (!focused || dismissedAc || !q || contacts.length === 0) return [];
    const existing = new Set(tokens.map((t) => t.address.toLowerCase()));
    return contacts
      .filter((c) => {
        const addr = c.address.toLowerCase();
        if (existing.has(addr)) return false;
        return addr.includes(q) || (c.name || '').toLowerCase().includes(q);
      })
      .sort((a, b) => {
        if (a.isVip !== b.isVip) return a.isVip ? -1 : 1;
        return b.messageCount - a.messageCount;
      })
      .slice(0, 7);
  }, [draft, focused, dismissedAc, contacts, tokens]);

  useEffect(() => {
    setActiveIdx(0);
  }, [draft]);

  const pickContact = (c: ContactSummary) => {
    const exists = tokens.some((t) => t.address.toLowerCase() === c.address.toLowerCase());
    if (!exists) {
      onChange([...tokens, { name: c.name || '', address: c.address }]);
    }
    setDraft('');
    setDismissedAc(false);
    setActiveIdx(0);
  };

  const commit = (raw: string): EmailAddress[] => {
    const parts = raw
      .replace(/[;；，]/g, ',')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    if (parts.length === 0) return tokens;
    const next = [...tokens];
    for (const p of parts) {
      if (!next.some((t) => t.address.toLowerCase() === p.toLowerCase())) {
        next.push({ name: '', address: p });
      }
    }
    onChange(next);
    setDraft('');
    setDismissedAc(false);
    return next;
  };

  if (flushRef) {
    flushRef.current = () => commit(draft);
  }

  return (
    <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 8, padding: '6px 14px', borderBottom: '1px solid var(--hairline)' }}>
      <span style={{ width: 54, fontSize: 12.5, color: 'var(--ink-3)', flexShrink: 0 }}>{label}</span>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, flex: 1, alignItems: 'center' }}>
        {tokens.map((t) => {
          const valid = emailRe.test(t.address);
          return (
            <span
              key={t.address}
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 5,
                padding: '2px 8px',
                borderRadius: 99,
                fontSize: 12,
                background: valid ? 'var(--accent-soft)' : 'rgba(229,72,77,0.14)',
                color: valid ? 'var(--accent)' : '#e5484d',
                border: `1px solid ${valid ? 'transparent' : 'rgba(229,72,77,0.35)'}`,
              }}
            >
              <span>{t.name ? `${t.name} <${t.address}>` : t.address}</span>
              <button
                type="button"
                style={{ border: 'none', background: 'transparent', padding: 0, display: 'inline-flex', color: 'inherit' }}
                onClick={() => onChange(tokens.filter((x) => x.address !== t.address))}
              >
                <X size={11} />
              </button>
            </span>
          );
        })}
        <input
          type="text"
          value={draft}
          placeholder={tokens.length === 0 ? placeholder : ''}
          style={{ border: 'none', outline: 'none', background: 'transparent', color: 'var(--ink)', fontSize: 13, flex: 1, minWidth: 140 }}
          onFocus={() => {
            setFocused(true);
            setDismissedAc(false);
          }}
          onChange={(e) => {
            setDraft(e.target.value);
            setDismissedAc(false);
          }}
          onBlur={() => {
            setFocused(false);
            commit(draft);
          }}
          onKeyDown={(e) => {
            // Allow Ctrl+Enter / Cmd+Enter to bubble up to ComposeModal's send shortcut
            if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
              return;
            }
            if (suggestions.length > 0) {
              if (e.key === 'ArrowDown') {
                e.preventDefault();
                setActiveIdx((i) => (i + 1) % suggestions.length);
                return;
              }
              if (e.key === 'ArrowUp') {
                e.preventDefault();
                setActiveIdx((i) => (i - 1 + suggestions.length) % suggestions.length);
                return;
              }
              if (e.key === 'Enter' || e.key === 'Tab') {
                e.preventDefault();
                pickContact(suggestions[activeIdx] ?? suggestions[0]);
                return;
              }
              if (e.key === 'Escape') {
                e.preventDefault();
                e.stopPropagation();
                e.nativeEvent.stopPropagation();
                setDismissedAc(true);
                return;
              }
            }
            if (e.key === 'Enter' || e.key === ',' || e.key === 'Tab') {
              if (draft.trim()) {
                e.preventDefault();
                commit(draft);
              }
            } else if (e.key === 'Backspace' && draft === '' && tokens.length > 0) {
              onChange(tokens.slice(0, -1));
            }
          }}
        />
      </div>

      {suggestions.length > 0 && (
        <div className="compose-autocomplete" onMouseDown={(e) => e.preventDefault()}>
          {suggestions.map((c, idx) => (
            <button
              key={c.address}
              type="button"
              className={`compose-ac-item ${idx === activeIdx ? 'active' : ''}`}
              onMouseDown={(e) => {
                e.preventDefault();
                pickContact(c);
              }}
              onMouseEnter={() => setActiveIdx(idx)}
            >
              <div style={{ display: 'flex', alignItems: 'center', gap: 7, minWidth: 0 }}>
                <div
                  className="avatar-circle"
                  style={{ width: 22, height: 22, fontSize: 10.5, background: 'var(--accent-soft)', color: 'var(--accent)' }}
                >
                  {(c.name || c.address).slice(0, 1).toUpperCase()}
                </div>
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', display: 'flex', alignItems: 'center', gap: 4 }}>
                    <span>{c.name || c.address}</span>
                    {c.isVip && <Star size={10} fill="#f59e0b" color="#f59e0b" />}
                  </div>
                  {c.name && (
                    <div style={{ fontSize: 11, color: 'var(--ink-3)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                      {c.address}
                    </div>
                  )}
                </div>
              </div>
              <span style={{ fontSize: 10.5, color: 'var(--ink-3)', flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>
                {c.messageCount}
              </span>
            </button>
          ))}
        </div>
      )}
    </div>
  );
};

const TEXT_COLORS = ['#1d1d1f', '#0071e3', '#e5484d', '#16a34a', '#d97706', '#7c3aed', '#6b7280'];

export const ComposeModal: React.FC<ComposeModalProps> = ({
  init,
  accounts,
  templates,
  contacts = [],
  undoSendDelay,
  onClose,
  onSent,
  onQueueSend,
}) => {
  const { t, tr, locale } = useI18n();
  const [accountId, setAccountId] = useState(init.accountId || accounts[0]?.id || '');
  const [to, setTo] = useState<EmailAddress[]>(init.to);
  const [cc, setCc] = useState<EmailAddress[]>(init.cc);
  const [bcc, setBcc] = useState<EmailAddress[]>(init.bcc ?? []);
  const [showCcBcc, setShowCcBcc] = useState(init.cc.length > 0 || (init.bcc?.length ?? 0) > 0);
  const [subject, setSubject] = useState(init.subject);
  const [attachments, setAttachments] = useState<OutgoingAttachment[]>(init.attachments ?? []);
  const [draftId, setDraftId] = useState(init.draftMessageId ?? '');
  const [showTemplates, setShowTemplates] = useState(false);
  const [showColors, setShowColors] = useState(false);
  const [showLinkInput, setShowLinkInput] = useState(false);
  const [linkUrl, setLinkUrl] = useState('https://');
  const [sending, setSending] = useState(false);
  const [errMsg, setErrMsg] = useState('');
  const [missingAttWarn, setMissingAttWarn] = useState(false);
  const [isDragOver, setIsDragOver] = useState(false);
  const [autoSaveLabel, setAutoSaveLabel] = useState('');
  const [dirtyTick, setDirtyTick] = useState(0);

  const fileInputRef = useRef<HTMLInputElement>(null);
  const editorRef = useRef<HTMLDivElement>(null);
  const savedRangeRef = useRef<Range | null>(null);
  const lastSavedSignature = useRef<string>('');
  const toFlushRef = useRef<(() => EmailAddress[]) | null>(null);
  const ccFlushRef = useRef<(() => EmailAddress[]) | null>(null);
  const bccFlushRef = useRef<(() => EmailAddress[]) | null>(null);
  const safeCloseRef = useRef<() => Promise<void>>(async () => {});

  const activeAccount = accounts.find((a) => a.id === accountId) ?? accounts[0];

  const sanitizedQuotedHtml = useMemo(
    () => (init.quotedHtml ? sanitizeEmailHtml(init.quotedHtml) : ''),
    [init.quotedHtml],
  );

  // Hydrate initial rich HTML once on mount (strictly DOM-sanitized to prevent Draft XSS)
  useEffect(() => {
    if (editorRef.current) {
      editorRef.current.innerHTML = init.bodyHtml
        ? sanitizeEmailHtml(init.bodyHtml, { stripStyles: true })
        : plainToInitialHTML(init.bodyText);
      // Place caret at top of editor for reply/forward convenience
      if (init.mode === 'reply' || init.mode === 'replyAll' || init.mode === 'forward') {
        editorRef.current.focus();
      }
    }
  }, []);

  const readEditorContent = () => {
    const el = editorRef.current;
    const html = el ? el.innerHTML : '';
    const plain = el ? (el.innerText || '').replace(/\r\n/g, '\n') : '';
    return { html, plain };
  };

  const markDirty = () => {
    setDirtyTick((v) => v + 1);
    if (missingAttWarn) setMissingAttWarn(false);
  };

  // 20-second Auto-Save Draft timer
  useEffect(() => {
    if (dirtyTick === 0) return;
    const timer = window.setTimeout(async () => {
      const { html, plain } = readEditorContent();
      const hasAny = Boolean(subject.trim() || plain.trim() || to.length > 0);
      if (!hasAny) return;
      const sig = `${accountId}|${subject}|${to.map((x) => x.address).join(',')}|${html}`;
      if (sig === lastSavedSignature.current) return;
      try {
        const { fullPlain, fullHtml } = await buildBodies(html, plain);
        const id = await api.saveDraft({
          accountId,
          to,
          cc,
          bcc,
          subject: subject || t('(无主题草稿)'),
          textBody: fullPlain,
          htmlBody: fullHtml,
          inReplyTo: init.inReplyTo,
          references: init.references,
          draftMessageId: draftId,
        });
        setDraftId(id);
        lastSavedSignature.current = sig;
        const nowStr = new Date().toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit', hour12: false });
        setAutoSaveLabel(tr(`草稿已自动保存 ${nowStr}`, `Draft saved ${nowStr}`, `下書き自動保存 ${nowStr}`));
      } catch {
        // silent background autosave
      }
    }, 20000);
    return () => window.clearTimeout(timer);
  }, [dirtyTick, accountId, to, cc, bcc, subject, draftId]);

  const execFmt = (cmd: string, val?: string) => {
    editorRef.current?.focus();
    document.execCommand(cmd, false, val);
    markDirty();
  };

  const insertLink = () => {
    const u = linkUrl.trim();
    if (!u || u === 'https://') {
      setShowLinkInput(false);
      return;
    }
    editorRef.current?.focus();
    if (savedRangeRef.current) {
      const sel = window.getSelection();
      if (sel) {
        sel.removeAllRanges();
        sel.addRange(savedRangeRef.current);
      }
    }
    const sel = window.getSelection();
    const safeHref = isSafeExternalUrl(u) ? u : `https://${u}`;
    const escAttr = (s: string) => s.replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    if (sel && sel.isCollapsed) {
      document.execCommand('insertHTML', false, `<a href="${escAttr(safeHref)}" target="_blank" rel="noopener">${escAttr(safeHref)}</a>`);
    } else {
      document.execCommand('createLink', false, safeHref);
    }
    setShowLinkInput(false);
    setLinkUrl('https://');
    markDirty();
  };

  const insertTable = () => {
    editorRef.current?.focus();
    const tbl = `<table style="border-collapse:collapse;width:100%;max-width:560px;margin:8px 0;font-size:13px;">
      <thead><tr>
        <th style="border:1px solid #d0d7de;padding:6px 10px;background:rgba(128,128,138,0.08);text-align:left;">${tr('项目', 'Item', '項目')}</th>
        <th style="border:1px solid #d0d7de;padding:6px 10px;background:rgba(128,128,138,0.08);text-align:left;">${tr('说明', 'Details', '詳細')}</th>
        <th style="border:1px solid #d0d7de;padding:6px 10px;background:rgba(128,128,138,0.08);text-align:left;">${tr('状态', 'Status', '状態')}</th>
      </tr></thead>
      <tbody>
        <tr><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td></tr>
        <tr><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td><td style="border:1px solid #d0d7de;padding:6px 10px;">&nbsp;</td></tr>
      </tbody>
    </table><p><br></p>`;
    document.execCommand('insertHTML', false, tbl);
    markDirty();
  };

  const handleAttachFiles = async (files: FileList | File[] | null) => {
    if (!files) return;
    const arr = Array.from(files);
    if (arr.length === 0) return;
    const added: OutgoingAttachment[] = [];
    for (const file of arr) {
      const b64 = await new Promise<string>((resolve) => {
        const reader = new FileReader();
        reader.onload = () => {
          const res = String(reader.result ?? '');
          const idx = res.indexOf(',');
          resolve(idx >= 0 ? res.slice(idx + 1) : res);
        };
        reader.readAsDataURL(file);
      });
      added.push({
        filename: file.name,
        mimeType: file.type || 'application/octet-stream',
        dataBase64: b64,
        isInline: false,
      });
    }
    setAttachments((prev) => [...prev, ...added]);
    setMissingAttWarn(false);
    markDirty();
  };

  // Support Ctrl+V pasting screenshots/images directly inline into the rich editor
  const handleEditorPaste = (e: React.ClipboardEvent<HTMLDivElement>) => {
    const items = e.clipboardData?.items;
    if (!items) return;
    for (const item of Array.from(items)) {
      if (item.type.startsWith('image/')) {
        const blob = item.getAsFile();
        if (!blob) continue;
        e.preventDefault();
        const reader = new FileReader();
        reader.onload = () => {
          const dataUrl = String(reader.result ?? '');
          if (dataUrl) {
            document.execCommand(
              'insertHTML',
              false,
              `<img src="${dataUrl}" style="max-width:100%;height:auto;border-radius:6px;margin:6px 0;" />`,
            );
            markDirty();
          }
        };
        reader.readAsDataURL(blob);
        return;
      }
    }
  };

  const applyTemplate = (tpl: MailTemplate) => {
    const today = new Date().toLocaleDateString(locale, { year: 'numeric', month: 'long', day: 'numeric' });
    const sender = activeAccount?.displayName || t('我');
    const recipient = to[0]?.name || to[0]?.address?.split('@')[0] || tr('您好', 'there', 'ご担当者様');
    const replaceVars = (s: string) =>
      s
        .replace(/\{\{(日期|date)\}\}/gi, today)
        .replace(/\{\{(发件人|sender)\}\}/gi, sender)
        .replace(/\{\{(收件人|recipient)\}\}/gi, recipient);
    if (!subject.trim()) setSubject(replaceVars(tpl.subject));
    const inserted = plainToInitialHTML(replaceVars(tpl.body));
    if (editorRef.current) {
      editorRef.current.focus();
      const existing = editorRef.current.innerHTML.trim();
      editorRef.current.innerHTML = existing ? `${inserted}<br><br>${existing}` : inserted;
    }
    setShowTemplates(false);
    markDirty();
  };

  const buildBodies = async (editorHtml?: string, editorPlain?: string) => {
    const content = editorHtml !== undefined && editorPlain !== undefined ? { html: editorHtml, plain: editorPlain } : readEditorContent();
    const fullPlain = init.quotedPlain ? `${content.plain}\n\n${init.quotedPlain}` : content.plain;
    let fullHtml = '';
    if (init.quotedHtml) {
      fullHtml = await api.composeFullHtml(content.html, content.plain, init.quotedHtml);
    } else {
      fullHtml = `<div style="font-family:'Segoe UI Variable','Segoe UI','Microsoft YaHei UI',sans-serif;font-size:14px;line-height:1.68;">${content.html}</div>`;
    }
    return { fullPlain, fullHtml, rawHtml: content.html, rawPlain: content.plain };
  };

  const flushPendingRecipients = () => ({
    effectiveTo: toFlushRef.current ? toFlushRef.current() : to,
    effectiveCc: ccFlushRef.current ? ccFlushRef.current() : cc,
    effectiveBcc: bccFlushRef.current ? bccFlushRef.current() : bcc,
  });

  const handleSaveDraft = async () => {
    try {
      const { effectiveTo, effectiveCc, effectiveBcc } = flushPendingRecipients();
      const { fullPlain, fullHtml } = await buildBodies();
      const id = await api.saveDraft({
        accountId,
        to: effectiveTo,
        cc: effectiveCc,
        bcc: effectiveBcc,
        subject: subject || t('(无主题草稿)'),
        textBody: fullPlain,
        htmlBody: fullHtml,
        inReplyTo: init.inReplyTo,
        references: init.references,
        draftMessageId: draftId,
      });
      setDraftId(id);
      onSent(t('已保存到草稿箱'));
    } catch (e) {
      setErrMsg(String(e));
    }
  };

  // Safe Close: if user has unsaved content, auto-save draft before closing so nothing is ever lost
  const handleSafeClose = async () => {
    const { effectiveTo, effectiveCc, effectiveBcc } = flushPendingRecipients();
    const { html, plain } = readEditorContent();
    const cleanedPlain = plain.replace(/^--\s*$/gm, '').trim();
    const hasContent = Boolean(dirtyTick > 0 && (subject.trim() || cleanedPlain.length > 0 || effectiveTo.length > 0));
    const sig = `${accountId}|${subject}|${effectiveTo.map((x) => x.address).join(',')}|${html}`;
    if (hasContent && sig !== lastSavedSignature.current) {
      try {
        const { fullPlain, fullHtml } = await buildBodies(html, plain);
        await api.saveDraft({
          accountId,
          to: effectiveTo,
          cc: effectiveCc,
          bcc: effectiveBcc,
          subject: subject || t('(无主题草稿)'),
          textBody: fullPlain,
          htmlBody: fullHtml,
          inReplyTo: init.inReplyTo,
          references: init.references,
          draftMessageId: draftId,
        });
        onSent(tr('关闭前已自动保存到草稿箱', 'Draft auto-saved before closing', '閉じる前に下書きを自動保存しました'));
      } catch {
        // ignore
      }
    }
    onClose();
  };
  safeCloseRef.current = handleSafeClose;

  // Handle Escape on window so closing always triggers safe-close (even when editor is unfocused)
  // and dismisses open toolbar popovers first before closing the modal
  useEffect(() => {
    const onWinKey = (e: KeyboardEvent) => {
      if (e.key !== 'Escape' || e.defaultPrevented) return;
      e.preventDefault();
      e.stopPropagation();
      if (showLinkInput || showColors || showTemplates) {
        setShowLinkInput(false);
        setShowColors(false);
        setShowTemplates(false);
        return;
      }
      void safeCloseRef.current();
    };
    window.addEventListener('keydown', onWinKey);
    return () => window.removeEventListener('keydown', onWinKey);
  }, [showLinkInput, showColors, showTemplates]);

  const handleSend = async (bypassAttachmentWarn = false) => {
    const { effectiveTo, effectiveCc, effectiveBcc } = flushPendingRecipients();
    if (effectiveTo.length === 0) {
      setErrMsg(t('请至少填写一位有效收件人'));
      return;
    }
    if (effectiveTo.some((r) => !emailRe.test(r.address))) {
      setErrMsg(t('收件人中包含格式不正确的邮箱地址'));
      return;
    }
    if (effectiveCc.some((r) => !emailRe.test(r.address)) || effectiveBcc.some((r) => !emailRe.test(r.address))) {
      setErrMsg(tr('抄送或密送中包含格式不正确的邮箱地址', 'Cc or Bcc contains an invalid email address', 'Cc または Bcc に無効なメールアドレスが含まれています'));
      return;
    }
    const { html, plain } = readEditorContent();
    if (!bypassAttachmentWarn && attachments.length === 0 && attachHintRe.test(`${subject}\n${plain}`)) {
      setMissingAttWarn(true);
      setErrMsg('');
      return;
    }

    setErrMsg('');
    setMissingAttWarn(false);
    setSending(true);
    try {
      const { fullPlain, fullHtml, rawHtml, rawPlain } = await buildBodies(html, plain);
      const allAtts = [...attachments, ...(init.inlineAttachments ?? [])];
      const req: SendEmailRequest = {
        accountId,
        to: effectiveTo,
        cc: effectiveCc,
        bcc: effectiveBcc,
        subject: subject || t('(无主题)'),
        textBody: fullPlain,
        htmlBody: fullHtml,
        inReplyTo: init.inReplyTo,
        references: init.references,
        attachments: allAtts,
        draftMessageId: draftId,
      };

      if (undoSendDelay > 0) {
        const reopenSnapshot: ComposeDraftInit = {
          ...init,
          accountId,
          to: effectiveTo,
          cc: effectiveCc,
          bcc: effectiveBcc,
          subject,
          bodyText: rawPlain,
          bodyHtml: rawHtml,
          attachments,
          draftMessageId: draftId,
        };
        onQueueSend(req, reopenSnapshot);
        onClose();
        return;
      }

      await api.sendEmail(req);
      onSent(t('邮件已发送'));
      onClose();
    } catch (e) {
      setErrMsg(String(e));
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="modal-backdrop">
      <div
        className="modal-window"
        style={{ width: 'min(940px, 94vw)', height: init.quotedHtml ? '88vh' : '78vh', position: 'relative' }}
        onDragOver={(e) => {
          if (e.dataTransfer.types.includes('Files')) {
            e.preventDefault();
            setIsDragOver(true);
          }
        }}
        onDragLeave={(e) => {
          if (e.currentTarget === e.target) setIsDragOver(false);
        }}
        onDrop={(e) => {
          e.preventDefault();
          setIsDragOver(false);
          if (e.dataTransfer.files && e.dataTransfer.files.length > 0) {
            void handleAttachFiles(e.dataTransfer.files);
          }
        }}
        onKeyDown={(e) => {
          if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
            e.preventDefault();
            void handleSend();
          }
        }}
      >
        {/* Drag-and-Drop Overlay */}
        {isDragOver && (
          <div className="compose-drop-overlay" onDragLeave={() => setIsDragOver(false)}>
            <UploadCloud size={36} style={{ color: 'var(--accent)' }} />
            <div style={{ fontSize: 15, fontWeight: 600 }}>
              {tr('松开鼠标即可添加为邮件附件', 'Drop files here to attach', 'ここにドロップして添付')}
            </div>
          </div>
        )}

        {/* Header Bar */}
        <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, minWidth: 0 }}>
            <strong style={{ whiteSpace: 'nowrap' }}>
              {init.mode === 'reply'
                ? t('回复邮件')
                : init.mode === 'replyAll'
                  ? t('全部回复')
                  : init.mode === 'forward'
                    ? t('转发邮件')
                    : init.mode === 'draft'
                      ? tr('编辑草稿', 'Edit Draft', '下書きを編集')
                      : t('撰写新邮件')}
            </strong>
            <select
              className="input-field"
              style={{ width: 'auto', maxWidth: 320, padding: '3px 8px', fontSize: 12 }}
              value={accountId}
              onChange={(e) => { setAccountId(e.target.value); markDirty(); }}
            >
              {accounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {tr('发件人：', 'From: ', '差出人：')}{a.displayName} &lt;{a.emailAddress}&gt;
                </option>
              ))}
            </select>
            {autoSaveLabel && (
              <span style={{ fontSize: 11, color: 'var(--ink-3)', display: 'inline-flex', alignItems: 'center', gap: 4, whiteSpace: 'nowrap' }}>
                <Check size={11} style={{ color: '#16a34a' }} /> {autoSaveLabel}
              </span>
            )}
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexShrink: 0 }}>
            <button type="button" className="btn" onClick={() => void handleSaveDraft()}>
              <Save size={13} /> {t('存草稿')}
            </button>
            <button type="button" className="btn btn-primary" disabled={sending} onClick={() => void handleSend()}>
              <Send size={13} /> {sending ? t('发送中…') : t('发送 (Ctrl+Enter)')}
            </button>
            <button type="button" className="btn-icon btn-danger" onClick={onClose} title={tr('舍弃不保存', 'Discard without saving', '保存せず破棄')}>
              <Trash2 size={14} />
            </button>
            <button type="button" className="btn-icon" onClick={() => void handleSafeClose()} title={tr('关闭（未保存内容将自动存草稿）', 'Close (auto-saves draft)', '閉じる（下書き自動保存）')}>
              <X size={16} />
            </button>
          </div>
        </div>

        {errMsg && (
          <div style={{ padding: '7px 14px', background: 'rgba(229,72,77,0.12)', color: '#e5484d', fontSize: 12.5 }}>
            {errMsg}
          </div>
        )}

        {/* Missing-Attachment Smart Guard Banner */}
        {missingAttWarn && (
          <div style={{ padding: '8px 14px', background: 'rgba(245,158,11,0.13)', borderBottom: '1px solid rgba(245,158,11,0.28)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10, fontSize: 12.5 }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: 7, color: '#b45309', fontWeight: 500 }}>
              <AlertTriangle size={15} />
              {tr(
                '你在邮件中提到了“附件”，但尚未添加任何文件。确定直接发送吗？',
                'You mentioned an attachment, but no files are attached. Send anyway?',
                '本文に「添付」とありますが、ファイルが添付されていません。このまま送信しますか？',
              )}
            </span>
            <div style={{ display: 'flex', gap: 6, flexShrink: 0 }}>
              <button type="button" className="btn" style={{ padding: '3px 10px', fontSize: 12 }} onClick={() => fileInputRef.current?.click()}>
                <Paperclip size={12} /> {t('添加附件')}
              </button>
              <button type="button" className="btn btn-primary" style={{ padding: '3px 10px', fontSize: 12 }} onClick={() => void handleSend(true)}>
                {tr('仍然发送', 'Send Anyway', 'このまま送信')}
              </button>
            </div>
          </div>
        )}

        {/* Recipients & Subject */}
        <div>
          <div style={{ position: 'relative' }}>
            <TokenInput label={t('收件人')} tokens={to} contacts={contacts} flushRef={toFlushRef} onChange={(v) => { setTo(v); markDirty(); }} placeholder={t('输入姓名或邮箱地址，回车确认')} />
            {!showCcBcc && (
              <button
                type="button"
                style={{ position: 'absolute', right: 12, top: 8, border: 'none', background: 'transparent', fontSize: 11.5, color: 'var(--accent)' }}
                onClick={() => setShowCcBcc(true)}
              >
                {t('抄送 / 密送')}
              </button>
            )}
          </div>
          {showCcBcc && (
            <>
              <TokenInput label={t('抄送')} tokens={cc} contacts={contacts} flushRef={ccFlushRef} onChange={(v) => { setCc(v); markDirty(); }} placeholder={t('抄送邮箱...')} />
              <TokenInput label={t('密送')} tokens={bcc} contacts={contacts} flushRef={bccFlushRef} onChange={(v) => { setBcc(v); markDirty(); }} placeholder={t('密送邮箱...')} />
            </>
          )}
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '7px 14px', borderBottom: '1px solid var(--hairline)' }}>
            <span style={{ width: 54, fontSize: 12.5, color: 'var(--ink-3)', flexShrink: 0 }}>{t('主题')}</span>
            <input
              type="text"
              value={subject}
              placeholder={t('输入邮件主题...')}
              onChange={(e) => { setSubject(e.target.value); markDirty(); }}
              style={{ border: 'none', outline: 'none', background: 'transparent', color: 'var(--ink)', fontSize: 14, fontWeight: 600, flex: 1 }}
            />
          </div>
        </div>

        {/* Rich-Text WYSIWYG Formatting Toolbar */}
        <div style={{ display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: 3, padding: '5px 12px', borderBottom: '1px solid var(--hairline)', background: 'var(--bg-list)', position: 'relative' }}>
          <button type="button" className="btn-icon" title={tr('加粗 (Ctrl+B)', 'Bold (Ctrl+B)', '太字 (Ctrl+B)')} onMouseDown={(e) => { e.preventDefault(); execFmt('bold'); }}>
            <Bold size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('斜体 (Ctrl+I)', 'Italic (Ctrl+I)', '斜体 (Ctrl+I)')} onMouseDown={(e) => { e.preventDefault(); execFmt('italic'); }}>
            <Italic size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('下划线 (Ctrl+U)', 'Underline (Ctrl+U)', '下線 (Ctrl+U)')} onMouseDown={(e) => { e.preventDefault(); execFmt('underline'); }}>
            <Underline size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('删除线', 'Strikethrough', '取り消し線')} onMouseDown={(e) => { e.preventDefault(); execFmt('strikeThrough'); }}>
            <Strikethrough size={14} />
          </button>

          {/* Text Color Picker */}
          <div style={{ position: 'relative' }}>
            <button
              type="button"
              className="btn-icon"
              title={tr('文字颜色', 'Text Color', '文字色')}
              onMouseDown={(e) => {
                e.preventDefault();
                setShowColors((v) => !v);
                setShowLinkInput(false);
                setShowTemplates(false);
              }}
            >
              <Palette size={14} />
            </button>
            {showColors && (
              <div className="popover-panel" style={{ left: 0, right: 'auto', top: 32, width: 'auto', flexDirection: 'row', gap: 6, padding: '7px 9px' }}>
                {TEXT_COLORS.map((c) => (
                  <button
                    key={c}
                    type="button"
                    style={{ width: 18, height: 18, borderRadius: '50%', border: '1px solid var(--hairline)', background: c }}
                    onMouseDown={(e) => {
                      e.preventDefault();
                      execFmt('foreColor', c);
                      setShowColors(false);
                    }}
                  />
                ))}
              </div>
            )}
          </div>

          <div style={{ width: 1, height: 16, background: 'var(--hairline)', margin: '0 4px' }} />

          <button type="button" className="btn-icon" title={tr('无序列表', 'Bulleted List', '箇条書き')} onMouseDown={(e) => { e.preventDefault(); execFmt('insertUnorderedList'); }}>
            <List size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('有序列表', 'Numbered List', '番号付きリスト')} onMouseDown={(e) => { e.preventDefault(); execFmt('insertOrderedList'); }}>
            <ListOrdered size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('引用块', 'Blockquote', '引用')} onMouseDown={(e) => { e.preventDefault(); execFmt('formatBlock', 'blockquote'); }}>
            <Quote size={14} />
          </button>

          {/* Insert Link Popover */}
          <div style={{ position: 'relative' }}>
            <button
              type="button"
              className="btn-icon"
              title={tr('插入链接', 'Insert Link', 'リンクを挿入')}
              onMouseDown={(e) => {
                e.preventDefault();
                const sel = window.getSelection();
                if (sel && sel.rangeCount > 0) savedRangeRef.current = sel.getRangeAt(0).cloneRange();
                setShowLinkInput((v) => !v);
                setShowColors(false);
                setShowTemplates(false);
              }}
            >
              <Link2 size={14} />
            </button>
            {showLinkInput && (
              <div className="popover-panel" style={{ left: 0, right: 'auto', top: 32, width: 290, gap: 8 }}>
                <div style={{ fontSize: 11.5, fontWeight: 600 }}>{tr('插入超链接', 'Insert URL', 'リンクを挿入')}</div>
                <div style={{ display: 'flex', gap: 6 }}>
                  <input
                    autoFocus
                    className="input-field"
                    value={linkUrl}
                    onChange={(e) => setLinkUrl(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') {
                        e.preventDefault();
                        insertLink();
                      }
                      if (e.key === 'Escape') {
                        e.preventDefault();
                        e.stopPropagation();
                        e.nativeEvent.stopPropagation();
                        setShowLinkInput(false);
                      }
                    }}
                  />
                  <button type="button" className="btn btn-primary" style={{ padding: '4px 10px', fontSize: 12 }} onClick={insertLink}>
                    {t('保存')}
                  </button>
                </div>
              </div>
            )}
          </div>

          <button type="button" className="btn-icon" title={tr('插入表格', 'Insert Table', '表を挿入')} onMouseDown={(e) => { e.preventDefault(); insertTable(); }}>
            <Table2 size={14} />
          </button>
          <button type="button" className="btn-icon" title={tr('清除格式', 'Clear Formatting', '書式をクリア')} onMouseDown={(e) => { e.preventDefault(); execFmt('removeFormat'); }}>
            <RemoveFormatting size={14} />
          </button>

          <div style={{ width: 1, height: 16, background: 'var(--hairline)', margin: '0 4px' }} />

          <input ref={fileInputRef} type="file" multiple hidden onChange={(e) => void handleAttachFiles(e.target.files)} />
          <button type="button" className="btn" style={{ padding: '3px 9px', fontSize: 12 }} onClick={() => fileInputRef.current?.click()}>
            <Paperclip size={13} /> {t('添加附件')}
          </button>
          <button type="button" className="btn" style={{ padding: '3px 9px', fontSize: 12 }} onClick={() => { setShowTemplates((v) => !v); setShowColors(false); setShowLinkInput(false); }}>
            <FileCode2 size={13} /> {t('套用模板')}
          </button>

          {showTemplates && (
            <div className="popover-panel" style={{ left: 260, right: 'auto', top: 36, width: 300 }}>
              <strong style={{ fontSize: 12.5 }}>{t('选择发信模板')}</strong>
              {templates.map((tpl) => (
                <button
                  key={tpl.id}
                  type="button"
                  className="sidebar-item"
                  style={{ padding: '6px 8px' }}
                  onClick={() => applyTemplate(tpl)}
                >
                  <div>
                    <div style={{ fontSize: 12.5, fontWeight: 600 }}>{tpl.name}</div>
                    <div style={{ fontSize: 11, color: 'var(--ink-3)' }}>{tpl.category}</div>
                  </div>
                </button>
              ))}
            </div>
          )}
        </div>

        {/* Attachments Preview */}
        {attachments.length > 0 && (
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, padding: '8px 14px', borderBottom: '1px solid var(--hairline)' }}>
            {attachments.map((att, idx) => (
              <span
                key={`${att.filename}-${idx}`}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '3px 9px', borderRadius: 8, background: 'var(--bg-list)', border: '1px solid var(--hairline)', fontSize: 12 }}
              >
                <Paperclip size={11} />
                <span>{att.filename}</span>
                <button
                  type="button"
                  style={{ border: 'none', background: 'transparent', padding: 0, color: '#e5484d' }}
                  onClick={() => setAttachments((prev) => prev.filter((_, i) => i !== idx))}
                >
                  <Trash2 size={11} />
                </button>
              </span>
            ))}
          </div>
        )}

        {/* Rich-Text WYSIWYG Editor + Live Split HTML-Preserved Quote Preview */}
        <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
          <div
            ref={editorRef}
            contentEditable
            suppressContentEditableWarning
            className="compose-rich-editor"
            data-placeholder={tr('在此输入正文内容… 支持富文本排版、直接粘贴截图 (Ctrl+V) 或拖拽文件添加附件', 'Write your message… Supports rich formatting, Ctrl+V screenshots, or drag-and-drop attachments', '本文を入力… リッチテキスト、スクリーンショット貼付 (Ctrl+V)、ファイル添付に対応')}
            onInput={markDirty}
            onPaste={handleEditorPaste}
            style={{
              flex: init.quotedHtml ? '0 0 46%' : '1 1 auto',
            }}
          />

          {init.quotedHtml && (
            <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', borderTop: '1px solid var(--hairline)', background: 'var(--bg-list)' }}>
              <div style={{ padding: '5px 14px', fontSize: 11.5, color: 'var(--ink-3)', display: 'flex', justifyContent: 'space-between', borderBottom: '1px solid var(--hairline)' }}>
                <span>{t('原始邮件 HTML 引用预览（发送时自动完整保留排版与表格）')}</span>
                <span>{t('仅预览')}</span>
              </div>
              <iframe
                title={t('引用邮件预览')}
                style={{ flex: 1, width: '100%', border: 'none', background: '#ffffff' }}
                sandbox="allow-same-origin"
                srcDoc={`<!DOCTYPE html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'; base-uri 'none';"><style>body{margin:12px;font-family:"Segoe UI","Microsoft YaHei UI",sans-serif;font-size:13.5px;line-height:1.65;color:#1d1d1f;}img{max-width:100%;height:auto;}</style></head><body>${sanitizedQuotedHtml}</body></html>`}
              />
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
