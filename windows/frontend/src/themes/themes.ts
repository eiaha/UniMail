import { AccountColor, VisualVibeId } from '../types/mail';
import type { ResolvedLang } from '../i18n';

export interface ThemePalette {
  chrome: string;
  sidebar: string;
  list: string;
  paper: string;
  surface: string;
  ink: string;
  ink2: string;
  ink3: string;
  hairline: string;
  accent: string;
  accentSoft: string;
  aura: string;
}

export interface CuratedTheme {
  id: VisualVibeId;
  name: string;
  subtitle: string;
  localizedName: Record<ResolvedLang, string>;
  localizedSubtitle: Record<ResolvedLang, string>;
  headingFont?: string;
  swatch: [string, string, string];
  light: ThemePalette;
  dark: ThemePalette;
}

export function getThemeText(theme: CuratedTheme, lang: ResolvedLang): { name: string; subtitle: string } {
  return {
    name: theme.localizedName[lang] ?? theme.name,
    subtitle: theme.localizedSubtitle[lang] ?? theme.subtitle,
  };
}

export const ACCOUNT_COLOR_HEX: Record<AccountColor, string> = {
  blue: '#0071e3',
  red: '#e5484d',
  green: '#22a06b',
  orange: '#f59e0b',
  purple: '#8b5cf6',
  teal: '#14b8a6',
  indigo: '#6366f1',
  pink: '#ec4899',
};

export const CURATED_THEMES: CuratedTheme[] = [
  {
    id: 'swiss',
    name: '极简瑞士',
    subtitle: '清爽克制 · 原生高效',
    localizedName: { 'zh-Hans': '极简瑞士', en: 'Minimal Swiss', ja: 'ミニマルスイス' },
    localizedSubtitle: { 'zh-Hans': '清爽克制 · 原生高效', en: 'Crisp restraint · Native clarity', ja: '端正で明快 · ネイティブ効率' },
    swatch: ['#f5f6f8', '#ffffff', '#0071e3'],
    light: {
      chrome: '#f4f5f7',
      sidebar: '#eceef2',
      list: '#f9fafb',
      paper: '#ffffff',
      surface: '#ffffff',
      ink: '#1d1d1f',
      ink2: '#575b66',
      ink3: '#86868b',
      hairline: 'rgba(0,0,0,0.08)',
      accent: '#0071e3',
      accentSoft: 'rgba(0,113,227,0.12)',
      aura: 'none',
    },
    dark: {
      chrome: '#1c1d20',
      sidebar: '#18191c',
      list: '#202125',
      paper: '#25262a',
      surface: '#2b2c31',
      ink: '#f5f5f7',
      ink2: '#a1a1a6',
      ink3: '#73757d',
      hairline: 'rgba(255,255,255,0.09)',
      accent: '#2997ff',
      accentSoft: 'rgba(41,151,255,0.18)',
      aura: 'none',
    },
  },
  {
    id: 'aurora',
    name: '流光暗夜',
    subtitle: '流动光晕 · 紫蓝星云',
    localizedName: { 'zh-Hans': '流光暗夜', en: 'Aurora Night', ja: 'オーロラナイト' },
    localizedSubtitle: { 'zh-Hans': '流动光晕 · 紫蓝星云', en: 'Fluid aura · Violet nebula', ja: '揺らぐ光彩 · 紫青の星雲' },
    swatch: ['#15172f', '#5e5ce6', '#2eb8f5'],
    light: {
      chrome: '#e9e7fb',
      sidebar: '#e4e0fa',
      list: '#f2f0fe',
      paper: '#faf9ff',
      surface: '#ffffff',
      ink: '#1a1830',
      ink2: '#555278',
      ink3: '#8480a6',
      hairline: 'rgba(72,56,168,0.11)',
      accent: '#5e5ce6',
      accentSoft: 'rgba(94,92,230,0.13)',
      aura: 'radial-gradient(circle at 90% 8%, rgba(115,82,245,0.18), transparent 52%), radial-gradient(circle at 12% 92%, rgba(46,184,242,0.13), transparent 48%)',
    },
    dark: {
      chrome: '#16172f',
      sidebar: '#12132a',
      list: '#1a1c37',
      paper: '#15172e',
      surface: '#1e2140',
      ink: '#f3f4ff',
      ink2: '#a8aed4',
      ink3: '#7379a6',
      hairline: 'rgba(165,175,255,0.12)',
      accent: '#7c7aff',
      accentSoft: 'rgba(124,122,255,0.22)',
      aura: 'radial-gradient(circle at 88% 10%, rgba(115,82,245,0.32), transparent 54%), radial-gradient(circle at 10% 90%, rgba(46,184,242,0.20), transparent 48%)',
    },
  },
  {
    id: 'warmPaper',
    name: '暖纸手账',
    subtitle: '温暖书纸 · 衬线阅读',
    localizedName: { 'zh-Hans': '暖纸手账', en: 'Warm Paper', ja: 'ウォームペーパー' },
    localizedSubtitle: { 'zh-Hans': '温暖书纸 · 衬线阅读', en: 'Tactile paper · Serif editorial', ja: '温かな紙面 · 明朝体リーディング' },
    headingFont: '"Georgia", "Songti SC", "STSong", "SimSun", serif',
    swatch: ['#e7dec9', '#fbf5e8', '#b86b27'],
    light: {
      chrome: '#e7dec9',
      sidebar: '#e2d7c0',
      list: '#f2ead8',
      paper: '#fbf5e8',
      surface: '#fffaf0',
      ink: '#2d2318',
      ink2: '#6b5944',
      ink3: '#96826a',
      hairline: 'rgba(92,62,28,0.12)',
      accent: '#b86b27',
      accentSoft: 'rgba(184,107,39,0.14)',
      aura: 'linear-gradient(135deg, rgba(217,158,82,0.12), transparent 55%, rgba(194,128,66,0.06))',
    },
    dark: {
      chrome: '#27211b',
      sidebar: '#221c17',
      list: '#2a241d',
      paper: '#251f19',
      surface: '#312921',
      ink: '#f5eadc',
      ink2: '#bfae98',
      ink3: '#8f7d68',
      hairline: 'rgba(245,220,185,0.11)',
      accent: '#e09850',
      accentSoft: 'rgba(224,152,80,0.20)',
      aura: 'linear-gradient(135deg, rgba(217,158,82,0.14), transparent 55%)',
    },
  },
  {
    id: 'cyberMono',
    name: '终端极客',
    subtitle: '等宽锐利 · 霓虹青绿',
    localizedName: { 'zh-Hans': '终端极客', en: 'Cyber Mono', ja: 'サイバーモノ' },
    localizedSubtitle: { 'zh-Hans': '等宽锐利 · 霓虹青绿', en: 'Sharp monospace · Neon cyan', ja: '等幅シャープ · ネオンシアン' },
    headingFont: 'ui-monospace, "Cascadia Code", "Consolas", monospace',
    swatch: ['#0b131b', '#0dd1c2', '#148ceb'],
    light: {
      chrome: '#dfebf1',
      sidebar: '#d7e6ed',
      list: '#eaf2f6',
      paper: '#f4f9fb',
      surface: '#ffffff',
      ink: '#0d222b',
      ink2: '#3f6270',
      ink3: '#6f909e',
      hairline: 'rgba(13,138,145,0.14)',
      accent: '#0891b2',
      accentSoft: 'rgba(8,145,178,0.14)',
      aura: 'linear-gradient(135deg, rgba(13,209,194,0.13), transparent 55%, rgba(20,140,235,0.09))',
    },
    dark: {
      chrome: '#0b131b',
      sidebar: '#090f16',
      list: '#0e1720',
      paper: '#0c141c',
      surface: '#13202c',
      ink: '#e4f7f8',
      ink2: '#89b7c2',
      ink3: '#5a838e',
      hairline: 'rgba(13,209,194,0.16)',
      accent: '#14d8c8',
      accentSoft: 'rgba(20,216,200,0.18)',
      aura: 'linear-gradient(135deg, rgba(13,209,194,0.20), transparent 55%, rgba(20,140,235,0.15))',
    },
  },
  {
    id: 'inkBamboo',
    name: '松烟墨韵',
    subtitle: '东方竹青 · 宣纸护眼',
    localizedName: { 'zh-Hans': '松烟墨韵', en: 'Ink Bamboo', ja: '松煙墨韻' },
    localizedSubtitle: { 'zh-Hans': '东方竹青 · 宣纸护眼', en: 'Calm jade green · Gentle on eyes', ja: '静謐な竹青 · 目に優しい和紙調' },
    swatch: ['#dfece5', '#f3f8f5', '#228b69'],
    light: {
      chrome: '#dfece5',
      sidebar: '#d7e7de',
      list: '#ebf4ef',
      paper: '#f5faf7',
      surface: '#ffffff',
      ink: '#172821',
      ink2: '#486357',
      ink3: '#749184',
      hairline: 'rgba(34,110,82,0.12)',
      accent: '#228b69',
      accentSoft: 'rgba(34,139,105,0.14)',
      aura: 'radial-gradient(circle at 88% 12%, rgba(46,158,122,0.12), transparent 54%)',
    },
    dark: {
      chrome: '#16211c',
      sidebar: '#121c18',
      list: '#192520',
      paper: '#15201b',
      surface: '#1f2e28',
      ink: '#e8f4ee',
      ink2: '#9ab8aa',
      ink3: '#6d8b7d',
      hairline: 'rgba(140,215,180,0.12)',
      accent: '#34c794',
      accentSoft: 'rgba(52,199,148,0.20)',
      aura: 'radial-gradient(circle at 88% 12%, rgba(46,158,122,0.20), transparent 54%)',
    },
  },
  {
    id: 'sakuraCream',
    name: '樱花奶霜',
    subtitle: '柔雾樱粉 · 轻盈奶霜',
    localizedName: { 'zh-Hans': '樱花奶霜', en: 'Sakura Cream', ja: '桜クリーム' },
    localizedSubtitle: { 'zh-Hans': '柔雾樱粉 · 轻盈奶霜', en: 'Soft blossom · Airy cream', ja: '柔らかな桜色 · 軽やかなクリーム' },
    swatch: ['#f9eaef', '#fff8fa', '#db547e'],
    light: {
      chrome: '#f9eaef',
      sidebar: '#f5e3e9',
      list: '#fcf3f6',
      paper: '#fff9fb',
      surface: '#ffffff',
      ink: '#2d1a22',
      ink2: '#6e4d5a',
      ink3: '#9c7886',
      hairline: 'rgba(204,78,120,0.12)',
      accent: '#d94d7a',
      accentSoft: 'rgba(217,77,122,0.13)',
      aura: 'radial-gradient(circle at 88% 12%, rgba(240,143,173,0.16), transparent 54%)',
    },
    dark: {
      chrome: '#291c22',
      sidebar: '#24181e',
      list: '#2d1f26',
      paper: '#271a21',
      surface: '#35242d',
      ink: '#fceef3',
      ink2: '#c9a1b0',
      ink3: '#96707f',
      hairline: 'rgba(255,185,210,0.12)',
      accent: '#f4729e',
      accentSoft: 'rgba(244,114,158,0.22)',
      aura: 'radial-gradient(circle at 88% 12%, rgba(240,143,173,0.20), transparent 54%)',
    },
  },
  {
    id: 'amberSunset',
    name: '琥珀日落',
    subtitle: '暖杏金沙 · 落日琥珀',
    localizedName: { 'zh-Hans': '琥珀日落', en: 'Amber Sunset', ja: 'アンバーサンセット' },
    localizedSubtitle: { 'zh-Hans': '暖杏金沙 · 落日琥珀', en: 'Warm apricot · Golden dusk', ja: '温かな杏色 · 夕暮れの琥珀' },
    swatch: ['#f9e9da', '#fff8f1', '#d96b1f'],
    light: {
      chrome: '#f9e9da',
      sidebar: '#f5e2cf',
      list: '#fcf2e7',
      paper: '#fff9f2',
      surface: '#ffffff',
      ink: '#2b1e12',
      ink2: '#70553e',
      ink3: '#9c7f67',
      hairline: 'rgba(186,98,32,0.12)',
      accent: '#d96b1f',
      accentSoft: 'rgba(217,107,31,0.14)',
      aura: 'linear-gradient(225deg, rgba(250,138,61,0.14), transparent 55%, rgba(245,189,77,0.09))',
    },
    dark: {
      chrome: '#2a1f18',
      sidebar: '#251a14',
      list: '#2e221a',
      paper: '#261c15',
      surface: '#35271e',
      ink: '#fbf0e6',
      ink2: '#c7aa93',
      ink3: '#947862',
      hairline: 'rgba(255,200,155,0.12)',
      accent: '#fb923c',
      accentSoft: 'rgba(251,146,60,0.22)',
      aura: 'linear-gradient(225deg, rgba(250,138,61,0.22), transparent 55%)',
    },
  },
  {
    id: 'oceanMidnight',
    name: '深海午夜',
    subtitle: '冰川雾蓝 · 静谧专注',
    localizedName: { 'zh-Hans': '深海午夜', en: 'Ocean Midnight', ja: 'オーシャンミッドナイト' },
    localizedSubtitle: { 'zh-Hans': '冰川雾蓝 · 静谧专注', en: 'Glacial blue · Deep focus', ja: '氷河の霧青 · 静かな集中' },
    swatch: ['#0f1829', '#3b82f6', '#dbeafe'],
    light: {
      chrome: '#e0ebf8',
      sidebar: '#d9e6f5',
      list: '#ecf3fb',
      paper: '#f7fafe',
      surface: '#ffffff',
      ink: '#102138',
      ink2: '#465e7d',
      ink3: '#748cab',
      hairline: 'rgba(30,90,170,0.12)',
      accent: '#1d6fe2',
      accentSoft: 'rgba(29,111,226,0.14)',
      aura: 'radial-gradient(circle at 14% 12%, rgba(41,122,224,0.15), transparent 55%)',
    },
    dark: {
      chrome: '#0f1829',
      sidebar: '#0c1424',
      list: '#121d2f',
      paper: '#0e1726',
      surface: '#17253d',
      ink: '#eaf2ff',
      ink2: '#98b0d4',
      ink3: '#6880a6',
      hairline: 'rgba(130,175,255,0.14)',
      accent: '#4f9cff',
      accentSoft: 'rgba(79,156,255,0.22)',
      aura: 'radial-gradient(circle at 14% 12%, rgba(41,122,224,0.26), transparent 55%)',
    },
  },
];

export function resolveTheme(id: VisualVibeId): CuratedTheme {
  return CURATED_THEMES.find((t) => t.id === id) ?? CURATED_THEMES[0];
}

export function resolveDarkMode(appearance: 'system' | 'light' | 'dark'): boolean {
  if (appearance === 'dark') return true;
  if (appearance === 'light') return false;
  return window.matchMedia?.('(prefers-color-scheme: dark)').matches ?? false;
}

let lastAppliedThemeKey = '';

export function applyThemeVariables(vibeId: VisualVibeId, appearance: 'system' | 'light' | 'dark') {
  const theme = resolveTheme(vibeId);
  const isDark = resolveDarkMode(appearance);
  const key = `${theme.id}|${isDark ? 'dark' : 'light'}`;
  if (key === lastAppliedThemeKey) return;
  lastAppliedThemeKey = key;

  const pal = isDark ? theme.dark : theme.light;
  const root = document.documentElement;
  root.dataset.theme = isDark ? 'dark' : 'light';
  root.style.setProperty('--bg-chrome', pal.chrome);
  root.style.setProperty('--bg-sidebar', pal.sidebar);
  root.style.setProperty('--bg-list', pal.list);
  root.style.setProperty('--bg-paper', pal.paper);
  root.style.setProperty('--bg-surface', pal.surface);
  root.style.setProperty('--ink', pal.ink);
  root.style.setProperty('--ink-2', pal.ink2);
  root.style.setProperty('--ink-3', pal.ink3);
  root.style.setProperty('--hairline', pal.hairline);
  root.style.setProperty('--accent', pal.accent);
  root.style.setProperty('--accent-soft', pal.accentSoft);
  root.style.setProperty('--aura-bg', pal.aura);
  root.style.setProperty('--heading-font', theme.headingFont ?? 'inherit');
}
