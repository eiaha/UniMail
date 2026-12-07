export type SecurityMode = 'implicitTLS' | 'startTLS' | 'plain';
export type AuthMethod = 'password' | 'oauth2';
export type AccountColor = 'blue' | 'red' | 'green' | 'orange' | 'purple' | 'teal' | 'indigo' | 'pink';
export type FolderRole = 'inbox' | 'sent' | 'drafts' | 'trash' | 'junk' | 'archive' | 'allMail' | 'custom';
export type VisualVibeId =
  | 'swiss'
  | 'aurora'
  | 'warmPaper'
  | 'cyberMono'
  | 'inkBamboo'
  | 'sakuraCream'
  | 'amberSunset'
  | 'oceanMidnight';

export interface EmailAddress {
  name: string;
  address: string;
}

export interface MailAccount {
  id: string;
  displayName: string;
  emailAddress: string;
  providerId: string;
  imapHost: string;
  imapPort: number;
  imapSecurity: SecurityMode;
  smtpHost: string;
  smtpPort: number;
  smtpSecurity: SecurityMode;
  authMethod: AuthMethod;
  oauthProvider?: string;
  oauthClientId?: string;
  requiresIMAPID: boolean;
  signature: string;
  color: AccountColor;
  isEnabled: boolean;
  isDemo: boolean;
  lastSyncDate?: string;
  lastError?: string;
}

export interface MailFolder {
  id: string;
  accountId: string;
  imapName: string;
  displayName: string;
  role: FolderRole;
  unreadCount: number;
  totalCount: number;
}

export interface MailAttachment {
  id: string;
  messageId: string;
  filename: string;
  mimeType: string;
  size: number;
  contentId?: string;
  isInline: boolean;
  dataBase64?: string;
}

export interface OutgoingAttachment {
  filename: string;
  mimeType: string;
  dataBase64?: string;
  contentId?: string;
  isInline: boolean;
}

export interface SmartHighlight {
  id: string;
  kind: 'verificationCode' | 'trackingNumber' | 'amount';
  label: string;
  copyValue: string;
}

export interface MailMessage {
  id: string;
  accountId: string;
  folderId: string;
  folderRole: FolderRole;
  uid: number;
  messageIdHeader?: string;
  inReplyTo?: string;
  references?: string;
  subject: string;
  from: EmailAddress;
  to: EmailAddress[];
  cc: EmailAddress[];
  bcc?: EmailAddress[];
  date: string;
  snippet: string;
  textBody?: string;
  htmlBody?: string;
  isRead: boolean;
  isStarred: boolean;
  hasAttachments: boolean;
  isBodyLoaded: boolean;
  size: number;
  label?: string;
  note?: string;
  snoozeUntil?: string;
  attachments?: MailAttachment[];
  highlights?: SmartHighlight[];
}

export interface MessageDetailResult {
  message: MailMessage;
  preparedHtml: string;
  blockedTrackerCount: number;
  blockedRemoteImageCount?: number;
  unsubscribeUrl?: string;
  sameSubjectCount: number;
  sameSenderCount: number;
}

export interface AttachmentPreviewResult {
  id: string;
  filename: string;
  mimeType: string;
  size: number;
  kind: 'image' | 'text' | 'unsupported';
  dataUrl?: string;
  textContent?: string;
}

export interface CorrespondenceResult {
  sameSubject: MailMessage[];
  sameSender: MailMessage[];
}

export interface QuotedBuildResult {
  quotedHtml: string;
  quotedPlain: string;
  inlineAttachments: OutgoingAttachment[];
  fileAttachments: OutgoingAttachment[];
}

export interface ProviderPreset {
  id: string;
  name: string;
  shortBadge: string;
  domains: string[];
  imapHost: string;
  imapPort: number;
  imapSecurity: SecurityMode;
  smtpHost: string;
  smtpPort: number;
  smtpSecurity: SecurityMode;
  requiresIMAPID: boolean;
  requiresAppPassword: boolean;
  supportsOAuth: boolean;
  defaultColor: AccountColor;
  authGuideTitle: string;
  authGuideSteps: string[];
  notes?: string;
}

export interface DetectedProvider {
  preset: ProviderPreset;
  imapHost: string;
  smtpHost: string;
}

export interface OAuthTokenBundle {
  accessToken: string;
  refreshToken: string;
  expiresAt: string;
  scope?: string;
  tokenType?: string;
  clientId?: string;
  clientSecret?: string;
  providerId?: string;
  email?: string;
}

export interface MailRule {
  id: string;
  name: string;
  isEnabled: boolean;
  accountId?: string;
  matchField: 'any' | 'from' | 'subject' | 'body';
  matchKeyword: string;
  action: 'mark_read' | 'star' | 'archive' | 'move_to_folder' | 'delete';
  targetFolderId?: string;
  createdAt?: string;
}

export interface MailTemplate {
  id: string;
  name: string;
  category: string;
  subject: string;
  body: string;
  isBuiltIn: boolean;
  createdAt?: string;
  updatedAt?: string;
}

export interface AttachmentCatalogItem {
  id: string;
  messageId: string;
  accountId: string;
  filename: string;
  mimeType: string;
  size: number;
  category: string;
  messageSubject: string;
  senderName: string;
  senderAddress: string;
  messageDate: string;
}

export interface ContactSummary {
  address: string;
  name: string;
  messageCount: number;
  lastMessageAt: string;
  accountIds: string[];
  isVip: boolean;
}

export type AppLanguagePref = 'system' | 'zh-Hans' | 'en' | 'ja';

export interface AppPreferences {
  language: AppLanguagePref;
  appearance: 'system' | 'light' | 'dark';
  visualVibe: VisualVibeId;
  listDensity: 'compact' | 'comfortable' | 'spacious';
  listPreviewLines: number;
  listTitleFirst: 'sender' | 'subject';
  listDateGrouping: boolean;
  listConversationFold: boolean;
  showListAvatars: boolean;
  showListHighlights: boolean;
  showAccountBadges: boolean;
  autoMarkReadDelay: number;
  autoSyncInterval: number;
  undoSendDelay?: number;
  autoStart?: boolean;
  blockTrackers: boolean;
  blockRemoteImages: boolean;
  closeToTray: boolean;
  lockOnLaunch: boolean;
  privacyPinHash?: string;
}

export interface SyncAccountStatus {
  accountId: string;
  status: 'syncing' | 'done' | 'error';
  error?: string;
}

export interface StorageStatus {
  activeDir: string;
  defaultDir: string;
  oneDriveDir?: string;
  databaseSizeKB: number;
  messageCount: number;
  accountCount: number;
  attachmentCount: number;
  backups: string[];
}

export interface MCPInfo {
  binaryPath: string;
  binaryExists: boolean;
  configJson: string;
  toolCount: number;
}

export interface UpdateRelease {
  version: string;
  build: number;
  pubDate?: string;
  minOS?: string;
  downloadUrl: string;
  portableUrl?: string;
  sha256?: string;
  portableSha256?: string;
  notes?: string;
}

export interface UpdateCheckResult {
  hasUpdate: boolean;
  currentVersion: string;
  currentBuild: number;
  release?: UpdateRelease;
  message: string;
  readyToRestart?: boolean;
}

export interface UpdateProgress {
  version: string;
  stage: 'downloading' | 'verifying' | 'extracting' | 'ready' | 'error';
  percent: number;
  bytesDownloaded: number;
  totalBytes: number;
  message?: string;
}

export interface BootstrapPayload {
  version: string;
  accounts: MailAccount[];
  folders: MailFolder[];
  preferences: AppPreferences;
  providers: ProviderPreset[];
  mcp: MCPInfo;
  undoLabel: string;
  attachmentCount?: number;
  starredCount?: number;
  todoCount?: number;
}

export interface SendEmailRequest {
  accountId: string;
  to: EmailAddress[];
  cc: EmailAddress[];
  bcc: EmailAddress[];
  subject: string;
  textBody: string;
  htmlBody: string;
  inReplyTo?: string;
  references?: string;
  attachments?: OutgoingAttachment[];
  draftMessageId?: string;
}

export type SidebarNavTarget =
  | { kind: 'mailbox'; view: 'unifiedInbox' | 'unread' | 'starred' | 'todos' | 'sent' | 'drafts' | 'archive' | 'trash' }
  | { kind: 'folder'; accountId: string; folderId: string; title: string }
  | { kind: 'tool'; tool: 'attachments' | 'rules' | 'contacts' | 'templates' | 'themes' | 'storage' | 'mcp' | 'help' };

export interface ComposeDraftInit {
  mode: 'new' | 'reply' | 'replyAll' | 'forward' | 'draft';
  accountId: string;
  to: EmailAddress[];
  cc: EmailAddress[];
  bcc?: EmailAddress[];
  subject: string;
  bodyText: string;
  bodyHtml?: string;
  quotedHtml?: string;
  quotedPlain?: string;
  inReplyTo?: string;
  references?: string;
  attachments?: OutgoingAttachment[];
  inlineAttachments?: OutgoingAttachment[];
  draftMessageId?: string;
}
