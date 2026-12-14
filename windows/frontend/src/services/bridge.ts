import {
  AppPreferences,
  AttachmentCatalogItem,
  AttachmentPreviewResult,
  BootstrapPayload,
  ContactSummary,
  CorrespondenceResult,
  DetectedProvider,
  MailAccount,
  MailFolder,
  MailMessage,
  MailRule,
  MailTemplate,
  MCPInfo,
  MessageDetailResult,
  OAuthTokenBundle,
  QuotedBuildResult,
  SendEmailRequest,
  StorageStatus,
  UpdateCheckResult,
} from '../types/mail';

declare global {
  interface Window {
    go?: {
      main?: {
        App?: Record<string, (...args: unknown[]) => Promise<unknown>>;
      };
    };
    runtime?: {
      EventsOn?: (event: string, cb: (...args: unknown[]) => void) => () => void;
    };
  }
}

function invoke<T>(method: string, ...args: unknown[]): Promise<T> {
  const fn = window.go?.main?.App?.[method];
  if (typeof fn === 'function') {
    return fn(...args) as Promise<T>;
  }
  return Promise.reject(new Error(`Wails runtime method "${method}" unavailable in browser preview`));
}

export const isWailsRuntime = (): boolean => typeof window.go?.main?.App?.GetBootstrap === 'function';

export const api = {
  getBootstrap: () => invoke<BootstrapPayload>('GetBootstrap'),
  loadDemoWorkspace: () => invoke<void>('LoadDemoWorkspace'),
  exitDemoWorkspace: () => invoke<void>('ExitDemoWorkspace'),

  detectProvider: (email: string) => invoke<DetectedProvider>('DetectProvider', email),
  startOAuthLogin: (providerId: string, customClientId: string, customClientSecret: string) =>
    invoke<OAuthTokenBundle>('StartOAuthLogin', providerId, customClientId, customClientSecret),
  testAccountConnection: (account: MailAccount, password: string, oauthAccessToken: string) =>
    invoke<void>('TestAccountConnection', account, password, oauthAccessToken),
  saveAccount: (account: MailAccount, password: string, oauthBundle?: OAuthTokenBundle) =>
    invoke<MailAccount>('SaveAccount', { account, password, oauthBundle }),
  updateAccountMeta: (accountId: string, displayName: string, color: string, signature: string) =>
    invoke<void>('UpdateAccountMeta', accountId, displayName, color, signature),
  deleteAccount: (accountId: string) => invoke<void>('DeleteAccount', accountId),
  batchAction: (messageIds: string[], action: 'read' | 'unread' | 'star' | 'archive' | 'delete') =>
    invoke<number>('BatchAction', messageIds, action),
  quitApplication: () => invoke<void>('QuitApplication'),

  // Native Frameless Window Controls & System Shell
  windowMinimise: () => invoke<void>('WindowMinimise'),
  windowToggleMaximise: () => invoke<boolean>('WindowToggleMaximise'),
  windowIsMaximised: () => invoke<boolean>('WindowIsMaximised'),
  windowClose: () => invoke<void>('WindowClose'),
  openExternalURL: (url: string) => invoke<void>('OpenExternalURL', url),
  getAutoStart: () => invoke<boolean>('GetAutoStart'),
  setAutoStart: (enabled: boolean) => invoke<void>('SetAutoStart', enabled),

  // Folder & Bulk List Operations
  createFolder: (accountId: string, name: string) => invoke<MailFolder>('CreateFolder', accountId, name),
  renameFolder: (accountId: string, folderId: string, newName: string) =>
    invoke<void>('RenameFolder', accountId, folderId, newName),
  deleteFolder: (accountId: string, folderId: string) => invoke<void>('DeleteFolder', accountId, folderId),
  emptyTrash: (accountId: string) => invoke<number>('EmptyTrash', accountId),
  markAllRead: (view: string, accountId: string, folderId: string) =>
    invoke<number>('MarkAllRead', view, accountId, folderId),
  loadOlderMessages: (accountId: string, folderId: string) =>
    invoke<number>('LoadOlderMessages', accountId, folderId),
  syncFolder: (accountId: string, folderId: string) =>
    invoke<number>('SyncFolder', accountId, folderId),

  syncAllAccounts: () => invoke<number>('SyncAllAccounts'),
  syncAccount: (accountId: string) => invoke<number>('SyncAccount', accountId),

  queryMessages: (req: {
    view: string;
    accountId: string;
    folderId: string;
    searchText: string;
    filter: string;
  }) => invoke<MailMessage[]>('QueryMessages', req),
  getMessageDetail: (messageId: string) => invoke<MessageDetailResult | null>('GetMessageDetail', messageId),
  getMessageDetailWithImages: (messageId: string) =>
    invoke<MessageDetailResult | null>('GetMessageDetailWithImages', messageId),
  getCorrespondence: (messageId: string) => invoke<CorrespondenceResult>('GetCorrespondence', messageId),
  buildQuotedReply: (messageId: string, style: 'reply' | 'forward') =>
    invoke<QuotedBuildResult>('BuildQuotedReply', messageId, style),
  composeFullHtml: (userHtml: string, userPlain: string, quotedHtml: string) =>
    invoke<string>('ComposeFullHTML', userHtml, userPlain, quotedHtml),

  toggleRead: (messageId: string, isRead: boolean) => invoke<void>('ToggleRead', messageId, isRead),
  toggleStar: (messageId: string, isStarred: boolean) => invoke<void>('ToggleStar', messageId, isStarred),
  archiveMessage: (messageId: string) => invoke<void>('ArchiveMessage', messageId),
  deleteMessage: (messageId: string) => invoke<void>('DeleteMessage', messageId),
  moveMessage: (messageId: string, targetFolderId: string, targetRole: string) =>
    invoke<void>('MoveMessage', messageId, targetFolderId, targetRole),
  undoLastAction: () => invoke<string>('UndoLastAction'),
  updateMessageMeta: (messageId: string, label: string, note: string, snoozeISO: string) =>
    invoke<void>('UpdateMessageMeta', messageId, label, note, snoozeISO),

  sendEmail: (req: SendEmailRequest) => invoke<void>('SendEmail', req),
  saveDraft: (req: SendEmailRequest) => invoke<string>('SaveDraft', req),

  getAttachmentCatalog: () => invoke<AttachmentCatalogItem[]>('GetAttachmentCatalog'),
  getAttachmentPreview: (attachmentId: string) =>
    invoke<AttachmentPreviewResult | null>('GetAttachmentPreview', attachmentId),
  saveAttachmentToDisk: (attachmentId: string) => invoke<string>('SaveAttachmentToDisk', attachmentId),
  saveAllAttachments: (messageId: string) => invoke<number>('SaveAllAttachments', messageId),
  exportMessageEML: (messageId: string) => invoke<string>('ExportMessageEML', messageId),

  getRules: () => invoke<MailRule[]>('GetRules'),
  saveRule: (rule: MailRule) => invoke<MailRule>('SaveRule', rule),
  deleteRule: (id: string) => invoke<void>('DeleteRule', id),
  runRulesNow: () => invoke<number>('RunRulesNow'),

  getContacts: () => invoke<ContactSummary[]>('GetContacts'),
  toggleVIPContact: (address: string) => invoke<boolean>('ToggleVIPContact', address),

  getTemplates: () => invoke<MailTemplate[]>('GetTemplates'),
  saveTemplate: (tpl: MailTemplate) => invoke<MailTemplate>('SaveTemplate', tpl),
  deleteTemplate: (id: string) => invoke<void>('DeleteTemplate', id),

  getPreferences: () => invoke<AppPreferences>('GetPreferences'),
  savePreferences: (prefs: AppPreferences) => invoke<void>('SavePreferences', prefs),
  setTrayLanguage: (lang: string) => invoke<void>('SetTrayLanguage', lang),
  setPrivacyPIN: (pin: string) => invoke<void>('SetPrivacyPIN', pin),
  verifyPrivacyPIN: (pin: string) => invoke<boolean>('VerifyPrivacyPIN', pin),

  getStorageStatus: () => invoke<StorageStatus>('GetStorageStatus'),
  chooseAndMigrateStorageDir: () => invoke<string>('ChooseAndMigrateStorageDir'),
  migrateStorageDirTo: (dir: string) => invoke<string>('MigrateStorageDirTo', dir),
  resetStorageToDefault: () => invoke<string>('ResetStorageToDefault'),
  useOneDriveStorage: () => invoke<string>('UseOneDriveStorage'),
  createBackupNow: () => invoke<string>('CreateBackupNow'),
  compactDatabase: () => invoke<{ beforeBytes: number; afterBytes: number; savedBytes: number }>('CompactDatabase'),
  restoreBackupNow: (backupDir: string) => invoke<void>('RestoreBackupNow', backupDir),
  openDataFolder: () => invoke<void>('OpenDataFolder'),
  getMCPInfo: () => invoke<MCPInfo>('GetMCPInfo'),
  checkForUpdates: () => invoke<UpdateCheckResult>('CheckForUpdates'),
  applyStagedUpdateAndRestart: () => invoke<void>('ApplyStagedUpdateAndRestart'),
  downloadAndInstallUpdate: (downloadUrl: string, expectedSha256: string) =>
    invoke<string>('DownloadAndInstallUpdate', downloadUrl, expectedSha256),
};
