import React, { useRef, useState } from 'react';
import { X, Send, Paperclip, FileCode2, Save, Trash2, Bold, Italic, List } from 'lucide-react';
import {
  ComposeDraftInit, EmailAddress, MailAccount, MailTemplate, OutgoingAttachment,
} from '../types/mail';
import { api } from '../services/bridge';
import { useI18n } from '../i18n';

interface ComposeModalProps {
  init: ComposeDraftInit;
  accounts: MailAccount[];
  templates: MailTemplate[];
  onClose: () => void;
  onSent: (msg: string) => void;
}

const emailRe = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const TokenInput: React.FC<{
  label: string;
  tokens: EmailAddress[];
  onChange: (next: EmailAddress[]) => void;
  placeholder?: string;
}> = ({ label, tokens, onChange, placeholder }) => {
  const [draft, setDraft] = useState('');

  const commit = (raw: string) => {
    const parts = raw
      .replace(/[;；，]/g, ',')
      .split(',')
      .map((s) => s.trim())
      .filter(Boolean);
    if (parts.length === 0) return;
    const next = [...tokens];
    for (const p of parts) {
      if (!next.some((t) => t.address.toLowerCase() === p.toLowerCase())) {
        next.push({ name: '', address: p });
      }
    }
    onChange(next);
    setDraft('');
  };

  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '6px 14px', borderBottom: '1px solid var(--hairline)' }}>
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
          onChange={(e) => setDraft(e.target.value)}
          onBlur={() => commit(draft)}
          onKeyDown={(e) => {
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
    </div>
  );
};

export const ComposeModal: React.FC<ComposeModalProps> = ({
  init,
  accounts,
  templates,
  onClose,
  onSent,
}) => {
  const { t, tr, locale } = useI18n();
  const [accountId, setAccountId] = useState(init.accountId || accounts[0]?.id || '');
  const [to, setTo] = useState<EmailAddress[]>(init.to);
  const [cc, setCc] = useState<EmailAddress[]>(init.cc);
  const [bcc, setBcc] = useState<EmailAddress[]>([]);
  const [showCcBcc, setShowCcBcc] = useState(init.cc.length > 0);
  const [subject, setSubject] = useState(init.subject);
  const [bodyText, setBodyText] = useState(init.bodyText);
  const [attachments, setAttachments] = useState<OutgoingAttachment[]>(init.attachments ?? []);
  const [draftId, setDraftId] = useState(init.draftMessageId ?? '');
  const [showTemplates, setShowTemplates] = useState(false);
  const [sending, setSending] = useState(false);
  const [errMsg, setErrMsg] = useState('');
  const fileInputRef = useRef<HTMLInputElement>(null);

  const activeAccount = accounts.find((a) => a.id === accountId) ?? accounts[0];

  const handleAttachFiles = async (files: FileList | null) => {
    if (!files) return;
    const added: OutgoingAttachment[] = [];
    for (const file of Array.from(files)) {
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
    setBodyText((prev) => (prev.trim() ? `${prev}\n\n${replaceVars(tpl.body)}` : replaceVars(tpl.body)));
    setShowTemplates(false);
  };

  const buildBodies = async () => {
    const plain = init.quotedPlain ? `${bodyText}\n\n${init.quotedPlain}` : bodyText;
    let htmlBody = '';
    if (init.quotedHtml) {
      htmlBody = await api.composeFullHtml('', bodyText, init.quotedHtml);
    } else {
      const escaped = bodyText.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
      htmlBody = `<div style="white-space:pre-wrap;font-family:'Segoe UI','Microsoft YaHei UI',sans-serif;font-size:14px;line-height:1.68;">${escaped}</div>`;
    }
    return { plain, htmlBody };
  };

  const handleSaveDraft = async () => {
    try {
      const { plain, htmlBody } = await buildBodies();
      const id = await api.saveDraft({
        accountId,
        to,
        cc,
        bcc,
        subject: subject || t('(无主题草稿)'),
        textBody: plain,
        htmlBody,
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

  const handleSend = async () => {
    if (to.length === 0) {
      setErrMsg(t('请至少填写一位有效收件人'));
      return;
    }
    if (to.some((r) => !emailRe.test(r.address))) {
      setErrMsg(t('收件人中包含格式不正确的邮箱地址'));
      return;
    }
    setErrMsg('');
    setSending(true);
    try {
      const { plain, htmlBody } = await buildBodies();
      const allAtts = [...attachments, ...(init.inlineAttachments ?? [])];
      await api.sendEmail({
        accountId,
        to,
        cc,
        bcc,
        subject: subject || t('(无主题)'),
        textBody: plain,
        htmlBody,
        inReplyTo: init.inReplyTo,
        references: init.references,
        attachments: allAtts,
        draftMessageId: draftId,
      });
      onSent(t('邮件已发送'));
      onClose();
    } catch (e) {
      setErrMsg(String(e));
    } finally {
      setSending(false);
    }
  };

  const insertSnippet = (prefix: string) => setBodyText((b) => b + prefix);

  return (
    <div className="modal-backdrop">
      <div
        className="modal-window"
        style={{ width: 'min(920px, 94vw)', height: init.quotedHtml ? '86vh' : '74vh' }}
        onKeyDown={(e) => {
          if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
            e.preventDefault();
            void handleSend();
          }
        }}
      >
        {/* Header Bar */}
        <div className="reader-toolbar" style={{ background: 'var(--bg-chrome)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <strong>
              {init.mode === 'reply'
                ? t('回复邮件')
                : init.mode === 'replyAll'
                  ? t('全部回复')
                  : init.mode === 'forward'
                    ? t('转发邮件')
                    : t('撰写新邮件')}
            </strong>
            <select
              className="input-field"
              style={{ width: 'auto', padding: '3px 8px', fontSize: 12 }}
              value={accountId}
              onChange={(e) => setAccountId(e.target.value)}
            >
              {accounts.map((a) => (
                <option key={a.id} value={a.id}>
                  {tr('发件人：', 'From: ', '差出人：')}{a.displayName} &lt;{a.emailAddress}&gt;
                </option>
              ))}
            </select>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <button type="button" className="btn" onClick={handleSaveDraft}>
              <Save size={13} /> {t('存草稿')}
            </button>
            <button type="button" className="btn btn-primary" disabled={sending} onClick={() => void handleSend()}>
              <Send size={13} /> {sending ? t('发送中…') : t('发送 (Ctrl+Enter)')}
            </button>
            <button type="button" className="btn-icon" onClick={onClose} title={t('关闭')}>
              <X size={16} />
            </button>
          </div>
        </div>

        {errMsg && (
          <div style={{ padding: '7px 14px', background: 'rgba(229,72,77,0.12)', color: '#e5484d', fontSize: 12.5 }}>
            {errMsg}
          </div>
        )}

        {/* Recipients & Subject */}
        <div>
          <div style={{ position: 'relative' }}>
            <TokenInput label={t('收件人')} tokens={to} onChange={setTo} placeholder={t('输入邮箱地址后按回车或逗号确认')} />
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
              <TokenInput label={t('抄送')} tokens={cc} onChange={setCc} placeholder={t('抄送邮箱...')} />
              <TokenInput label={t('密送')} tokens={bcc} onChange={setBcc} placeholder={t('密送邮箱...')} />
            </>
          )}
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '7px 14px', borderBottom: '1px solid var(--hairline)' }}>
            <span style={{ width: 54, fontSize: 12.5, color: 'var(--ink-3)', flexShrink: 0 }}>{t('主题')}</span>
            <input
              type="text"
              value={subject}
              placeholder={t('输入邮件主题...')}
              onChange={(e) => setSubject(e.target.value)}
              style={{ border: 'none', outline: 'none', background: 'transparent', color: 'var(--ink)', fontSize: 14, fontWeight: 600, flex: 1 }}
            />
          </div>
        </div>

        {/* Formatting & Tools Strip */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '6px 14px', borderBottom: '1px solid var(--hairline)', background: 'var(--bg-list)', position: 'relative' }}>
          <button type="button" className="btn-icon" title={t('加粗提示')} onClick={() => insertSnippet(tr('**重点内容**', '**important**', '**重要**'))}>
            <Bold size={14} />
          </button>
          <button type="button" className="btn-icon" title={t('斜体提示')} onClick={() => insertSnippet(tr('_备注_', '_note_', '_メモ_'))}>
            <Italic size={14} />
          </button>
          <button type="button" className="btn-icon" title={t('列表项')} onClick={() => insertSnippet('\n- ')}>
            <List size={14} />
          </button>
          <div style={{ width: 1, height: 16, background: 'var(--hairline)', margin: '0 4px' }} />
          <input ref={fileInputRef} type="file" multiple hidden onChange={(e) => void handleAttachFiles(e.target.files)} />
          <button type="button" className="btn" style={{ padding: '3px 9px', fontSize: 12 }} onClick={() => fileInputRef.current?.click()}>
            <Paperclip size={13} /> {t('添加附件')}
          </button>
          <button type="button" className="btn" style={{ padding: '3px 9px', fontSize: 12 }} onClick={() => setShowTemplates((v) => !v)}>
            <FileCode2 size={13} /> {t('套用模板')}
          </button>

          {showTemplates && (
            <div className="popover-panel" style={{ left: 160, right: 'auto', top: 36, width: 300 }}>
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

        {/* Editor + Live Split HTML-Preserved Quote Preview */}
        <div style={{ flex: 1, minHeight: 0, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
          <textarea
            value={bodyText}
            onChange={(e) => setBodyText(e.target.value)}
            placeholder={t('在此输入正文内容...')}
            style={{
              flex: init.quotedHtml ? '0 0 44%' : '1 1 auto',
              border: 'none',
              outline: 'none',
              resize: 'none',
              padding: '14px 18px',
              background: 'var(--bg-paper)',
              color: 'var(--ink)',
              fontSize: 14,
              lineHeight: 1.7,
            }}
          />

          {init.quotedHtml && (
            <div style={{ flex: '1 1 56%', borderTop: '1px solid var(--hairline)', display: 'flex', flexDirection: 'column', minHeight: 0 }}>
              <div style={{ padding: '5px 14px', fontSize: 11.5, color: 'var(--ink-3)', background: 'var(--bg-list)', borderBottom: '1px solid var(--hairline)' }}>
                {t('原始 HTML 引用实时预览（发送时将 100% 保留表格、样式与内嵌图片）')}
              </div>
              <iframe
                title={t('引用预览')}
                style={{ flex: 1, width: '100%', border: 'none', background: '#fff' }}
                sandbox="allow-popups"
                srcDoc={`<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{margin:12px;font-family:"Segoe UI","Microsoft YaHei UI",sans-serif;font-size:13.5px;line-height:1.6;color:#1d1d1f;}img{max-width:100%;height:auto;}</style></head><body>${init.quotedHtml}</body></html>`}
              />
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
