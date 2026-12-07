import React, { useEffect, useMemo, useRef, useState } from 'react';
import { ChevronUp, ChevronDown, X, Reply, ReplyAll, Forward, Archive, Trash2 } from 'lucide-react';
import { MailAccount, MailMessage, MessageDetailResult } from '../types/mail';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';
import { isSafeExternalUrl, sanitizeEmailHtml } from '../utils/sanitizeHtml';

interface StandaloneReaderModalProps {
  messageId: string;
  allMessages: MailMessage[];
  accounts: MailAccount[];
  onClose: () => void;
  onNavigateId: (id: string) => void;
  onReply: (msg: MailMessage, replyAll: boolean) => void;
  onForward: (msg: MailMessage) => void;
  onArchive: (msg: MailMessage) => void;
  onDelete: (msg: MailMessage) => void;
}

export const StandaloneReaderModal: React.FC<StandaloneReaderModalProps> = ({
  messageId,
  allMessages,
  accounts,
  onClose,
  onNavigateId,
  onReply,
  onForward,
  onArchive,
  onDelete,
}) => {
  const { t, tr, locale } = useI18n();
  const [detail, setDetail] = useState<MessageDetailResult | null>(null);
  const [loadFailed, setLoadFailed] = useState(false);
  const [frameHeight, setFrameHeight] = useState(500);
  const frameRef = useRef<HTMLIFrameElement>(null);
  const boundDocsRef = useRef<WeakSet<Document>>(new WeakSet());

  useEffect(() => {
    let active = true;
    setDetail(null);
    setLoadFailed(false);
    setFrameHeight(500);
    void api
      .getMessageDetail(messageId)
      .then((res) => {
        if (active) {
          setDetail(res);
          setLoadFailed(!res);
        }
      })
      .catch(() => {
        if (active) {
          setDetail(null);
          setLoadFailed(true);
        }
      });
    return () => {
      active = false;
    };
  }, [messageId]);

  const measureFrameHeight = () => {
    const f = frameRef.current;
    if (!f) return;
    try {
      const doc = f.contentDocument;
      if (!doc || !doc.body) return;
      const rawH = Math.max(doc.body.scrollHeight, Math.ceil(doc.body.getBoundingClientRect().height), 460);
      const clamped = Math.min(24000, rawH + 24);
      setFrameHeight((prev) => (Math.abs(prev - clamped) <= 3 ? prev : clamped));
    } catch {
      // ignore
    }
  };

  const syncStandaloneFrame = () => {
    measureFrameHeight();
    const f = frameRef.current;
    if (!f) return;
    try {
      const doc = f.contentDocument;
      if (!doc || !doc.body) return;
      if (!boundDocsRef.current.has(doc)) {
        boundDocsRef.current.add(doc);
        doc.addEventListener('click', (ev) => {
          const anchor = (ev.target as HTMLElement | null)?.closest('a');
          if (!anchor) return;
          ev.preventDefault();
          const href = (anchor.getAttribute('href') || '').trim();
          if (isSafeExternalUrl(href)) {
            void api.openExternalURL(href).catch(() => window.open(href, '_blank', 'noopener,noreferrer'));
          }
        });
      }
    } catch {
      // ignore
    }
  };

  const idx = allMessages.findIndex((m) => m.id === messageId);
  const canPrev = idx > 0;
  const canNext = idx >= 0 && idx < allMessages.length - 1;

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        onClose();
        return;
      }
      if ((e.ctrlKey || e.metaKey) && e.key === 'ArrowUp' && canPrev) {
        e.preventDefault();
        onNavigateId(allMessages[idx - 1].id);
      }
      if ((e.ctrlKey || e.metaKey) && e.key === 'ArrowDown' && canNext) {
        e.preventDefault();
        onNavigateId(allMessages[idx + 1].id);
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [allMessages, idx, canPrev, canNext, onClose, onNavigateId]);

  const sanitizedHtml = useMemo(
    () => (detail?.preparedHtml ? sanitizeEmailHtml(detail.preparedHtml) : ''),
    [detail?.preparedHtml],
  );

  const srcDoc = useMemo(
    () =>
      sanitizedHtml
        ? `<!DOCTYPE html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'none'; object-src 'none'; base-uri 'none';"><style>html,body{margin:0;padding:4px;font-family:"Segoe UI Variable","Segoe UI","Microsoft YaHei UI",sans-serif;font-size:14.5px;line-height:1.7;color:#1d1d1f;overflow-x:auto;overflow-y:hidden;}img{max-width:100%;height:auto;}a{color:#0071e3;cursor:pointer;}</style></head><body>${sanitizedHtml}</body></html>`
        : '',
    [sanitizedHtml],
  );

  const msg = detail?.message;
  const acc = accounts.find((a) => a.id === msg?.accountId);
  const sep = tr('、', ', ', '、');

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-window" style={{ width: 'min(1000px, 94vw)', height: '86vh' }} onClick={(e) => e.stopPropagation()}>
        <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <button
              type="button"
              className="btn-icon"
              disabled={!canPrev}
              title={t('上一封 (Ctrl+↑)')}
              onClick={() => canPrev && onNavigateId(allMessages[idx - 1].id)}
            >
              <ChevronUp size={16} />
            </button>
            <button
              type="button"
              className="btn-icon"
              disabled={!canNext}
              title={t('下一封 (Ctrl+↓)')}
              onClick={() => canNext && onNavigateId(allMessages[idx + 1].id)}
            >
              <ChevronDown size={16} />
            </button>
            <span style={{ fontSize: 12, color: 'var(--ink-3)', marginLeft: 4 }}>
              {t('独立阅读窗口')} {idx >= 0 ? `(${idx + 1} / ${allMessages.length})` : ''}
            </span>
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            {msg && (
              <>
                <button type="button" className="btn" onClick={() => onReply(msg, false)}>
                  <Reply size={13} /> {t('回复')}
                </button>
                <button type="button" className="btn" onClick={() => onReply(msg, true)}>
                  <ReplyAll size={13} /> {t('全部回复')}
                </button>
                <button type="button" className="btn" onClick={() => onForward(msg)}>
                  <Forward size={13} /> {t('转发')}
                </button>
                <button type="button" className="btn-icon" onClick={() => { onArchive(msg); onClose(); }} title={t('归档')}>
                  <Archive size={15} />
                </button>
                <button type="button" className="btn-icon btn-danger" onClick={() => { onDelete(msg); onClose(); }} title={t('删除')}>
                  <Trash2 size={15} />
                </button>
              </>
            )}
            <button type="button" className="btn-icon" onClick={onClose} title={t('关闭 (Esc)')}>
              <X size={16} />
            </button>
          </div>
        </div>

        <div className="reader-scroll" style={{ background: 'var(--bg-paper)' }}>
          {!msg ? (
            <div style={{ padding: 40, textAlign: 'center', color: 'var(--ink-3)' }}>
              {loadFailed
                ? tr('邮件加载失败，请重试或关闭窗口', 'Failed to load message', 'メールの読み込みに失敗しました')
                : t('正在加载邮件内容…')}
            </div>
          ) : (
            <>
              <div style={{ fontSize: 12, color: 'var(--ink-3)', marginBottom: 6 }}>
                {acc?.displayName} ({acc?.emailAddress}) · {new Date(msg.date).toLocaleString(locale)}
              </div>
              <h1 className="reader-subject">{msg.subject}</h1>
              <div style={{ fontSize: 13, color: 'var(--ink-2)', marginBottom: 16, paddingBottom: 12, borderBottom: '1px solid var(--hairline)' }}>
                {tr('发件人：', 'From: ', '差出人：')}<strong>{msg.from.name || msg.from.address}</strong> &lt;{msg.from.address}&gt;
                <br />
                {tr('收件人：', 'To: ', '宛先：')}{msg.to.map((r) => r.name || r.address).join(sep)}
              </div>
              {srcDoc ? (
                <div style={{ background: '#fff', borderRadius: 12, padding: 14, border: '1px solid var(--hairline)' }}>
                  <iframe
                    ref={frameRef}
                    title={t('独立窗口正文')}
                    className="reader-iframe"
                    style={{ height: `${frameHeight}px`, minHeight: 460 }}
                    sandbox="allow-same-origin"
                    onLoad={() => {
                      syncStandaloneFrame();
                      setTimeout(measureFrameHeight, 250);
                    }}
                    srcDoc={srcDoc}
                  />
                </div>
              ) : (
                <div style={{ whiteSpace: 'pre-wrap', fontSize: 14.5, lineHeight: 1.75 }}>{msg.textBody || msg.snippet}</div>
              )}
            </>
          )}
        </div>
      </div>
    </div>
  );
};
