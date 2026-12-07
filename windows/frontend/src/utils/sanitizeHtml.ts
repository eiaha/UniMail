const DANGEROUS_ELEMENTS = new Set([
  'script',
  'iframe',
  'frame',
  'frameset',
  'object',
  'embed',
  'applet',
  'svg',
  'math',
  'meta',
  'base',
  'form',
  'input',
  'button',
  'textarea',
  'select',
  'link',
  'noscript',
]);

const URL_ATTRS = new Set(['href', 'src', 'action', 'poster', 'background', 'cite', 'data']);
const SAFE_DATA_IMAGE_RE = /^data:image\/(png|jpeg|jpg|gif|webp|bmp);base64,/i;
const FORBIDDEN_PROTOCOL_RE = /^(?:javascript|vbscript|file|data):/i;

export function isSafeExternalUrl(raw: string): boolean {
  const trimmed = raw.trim();
  return /^(https?:|mailto:)/i.test(trimmed);
}

function isAllowedUrlValue(raw: string): boolean {
  const normalized = raw.replace(/[\u0000-\u0020]+/g, '');
  if (!normalized) return true;
  if (FORBIDDEN_PROTOCOL_RE.test(normalized)) {
    return SAFE_DATA_IMAGE_RE.test(normalized);
  }
  return true;
}

function sanitizeStyleText(css: string): string {
  // Strip CSS comments first so obfuscated tokens like expr/**/ession( cannot slip through
  let cleaned = css.replace(/\/\*[\s\S]*?\*\//g, '');
  cleaned = cleaned.replace(/@import\b[^;]*(;|$)/gi, '');
  cleaned = cleaned.replace(/expression\s*\(/gi, 'blocked(');
  cleaned = cleaned.replace(/javascript\s*:/gi, 'blocked:');
  cleaned = cleaned.replace(/vbscript\s*:/gi, 'blocked:');
  cleaned = cleaned.replace(/behavior\s*:/gi, 'blocked:');
  cleaned = cleaned.replace(/-moz-binding\s*:/gi, 'blocked:');
  cleaned = cleaned.replace(/<\/style/gi, '<\\/style');
  cleaned = cleaned.replace(/url\(\s*(['"]?)(.*?)\1\s*\)/gi, (match, _q, inner: string) => {
    return isAllowedUrlValue(inner) ? match : 'url()';
  });
  return cleaned;
}

function sanitizeSrcset(raw: string): string {
  const candidates = raw
    .split(',')
    .map((part) => part.trim())
    .filter(Boolean);
  const safe: string[] = [];
  for (const cand of candidates) {
    const firstToken = cand.split(/\s+/)[0] || '';
    if (isAllowedUrlValue(firstToken)) {
      safe.push(cand);
    }
  }
  return safe.join(', ');
}

export interface SanitizeHtmlOptions {
  /** Strip <style> tags entirely (recommended when injecting HTML into the main app DOM, e.g. compose editor). */
  stripStyles?: boolean;
}

/**
 * Browser-native DOM HTML sanitizer using an inert DOMParser document (zero script/network execution).
 */
export function sanitizeEmailHtml(html: string, options?: SanitizeHtmlOptions): string {
  if (!html) return '';
  const stripStyles = Boolean(options?.stripStyles);
  const doc = new DOMParser().parseFromString(html, 'text/html');

  const preservedHeadStyles: string[] = [];
  if (!stripStyles && doc.head) {
    const headStyles = Array.from(doc.head.querySelectorAll('style'));
    for (const styleEl of headStyles) {
      const cleanedCss = sanitizeStyleText(styleEl.textContent || '');
      if (cleanedCss.trim()) {
        preservedHeadStyles.push(`<style>${cleanedCss}</style>`);
      }
    }
  }

  const root = doc.body;
  if (!root) return preservedHeadStyles.join('');

  // Walk in reverse document order or snapshot array so removals never skip siblings
  const allElements = Array.from(root.querySelectorAll('*'));
  for (const el of allElements) {
    if (!el.isConnected) continue;
    const tag = el.tagName.toLowerCase();

    if (DANGEROUS_ELEMENTS.has(tag) || (stripStyles && tag === 'style')) {
      el.remove();
      continue;
    }

    if (tag === 'style') {
      const cleanedCss = sanitizeStyleText(el.textContent || '');
      if (!cleanedCss.trim()) {
        el.remove();
        continue;
      }
      el.textContent = cleanedCss;
    }

    // Inspect all attributes on remaining elements
    const attrs = Array.from(el.attributes);
    for (const attr of attrs) {
      const nameLower = attr.name.toLowerCase();
      const val = attr.value;

      if (
        nameLower.startsWith('on') ||
        nameLower === 'srcdoc' ||
        nameLower === 'formaction' ||
        nameLower === 'xlink:href' ||
        nameLower === 'dynsrc' ||
        nameLower === 'lowsrc'
      ) {
        el.removeAttribute(attr.name);
        continue;
      }

      if (URL_ATTRS.has(nameLower)) {
        if (!isAllowedUrlValue(val)) {
          el.removeAttribute(attr.name);
        }
        continue;
      }

      if (nameLower === 'srcset') {
        const cleanedSrcset = sanitizeSrcset(val);
        if (cleanedSrcset) {
          el.setAttribute(attr.name, cleanedSrcset);
        } else {
          el.removeAttribute(attr.name);
        }
        continue;
      }

      if (nameLower === 'style') {
        const cleanedInline = sanitizeStyleText(val);
        if (cleanedInline.trim()) {
          el.setAttribute(attr.name, cleanedInline);
        } else {
          el.removeAttribute(attr.name);
        }
      }
    }
  }

  return preservedHeadStyles.length > 0
    ? `${preservedHeadStyles.join('')}${root.innerHTML}`
    : root.innerHTML;
}
