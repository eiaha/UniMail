package com.unimail.android

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.unimail.android.ui.*
import com.unimail.android.ui.screens.*
import com.unimail.android.ui.theme.UniMailTheme
import java.io.File

class MainActivity : FragmentActivity() {

    private val viewModel: UniMailViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        handleMailtoIntent(intent)

        setContent {
            val state by viewModel.uiState.collectAsStateWithLifecycle()
            val snackbarHostState = remember { SnackbarHostState() }

            LaunchedEffect(Unit) {
                viewModel.effects.collect { effect ->
                    when (effect) {
                        is UiEffect.OpenCustomTab -> launchCustomTab(effect.url)
                        is UiEffect.OpenExternalUrl -> openExternalUrl(effect.url)
                        is UiEffect.ShareFile -> shareFile(effect.file, effect.mimeType, effect.chooserTitle)
                        is UiEffect.OpenFile -> openFile(effect.file, effect.mimeType)
                        is UiEffect.OpenTranslateIntent -> openTranslate(effect.text)
                        is UiEffect.ShowToast -> {
                            Toast.makeText(this@MainActivity, effect.message, Toast.LENGTH_SHORT).show()
                        }
                        is UiEffect.ShowUndoSnackbar -> {
                            val res = snackbarHostState.showSnackbar(
                                message = effect.message,
                                actionLabel = "撤销",
                                duration = SnackbarDuration.Long,
                            )
                            if (res == SnackbarResult.ActionPerformed) {
                                viewModel.undoLastAction()
                            }
                        }
                    }
                }
            }

            UniMailTheme(
                visualVibe = state.bootstrap.preferences.visualVibe,
                appearance = state.bootstrap.preferences.appearance,
            ) {
                Box(modifier = Modifier.fillMaxSize()) {
                    UniMailRootContent(
                        state = state,
                        viewModel = viewModel,
                        snackbarHostState = snackbarHostState,
                    )

                    if (state.isPrivacyLocked) {
                        PrivacyLockOverlay(
                            onRequestUnlock = { triggerBiometricUnlock() },
                        )
                        LaunchedEffect(Unit) {
                            triggerBiometricUnlock()
                        }
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleMailtoIntent(intent)
    }

    private fun handleMailtoIntent(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.scheme.equals("mailto", ignoreCase = true)) {
            viewModel.openNewCompose(mailtoUri = data)
        }
    }

    private fun launchCustomTab(url: String) {
        runCatching {
            val customTabs = CustomTabsIntent.Builder()
                .setShowTitle(true)
                .build()
            customTabs.launchUrl(this, Uri.parse(url))
        }.onFailure {
            openExternalUrl(url)
        }
    }

    private fun openExternalUrl(url: String) {
        runCatching {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        }.onFailure {
            Toast.makeText(this, "无法打开链接: $url", Toast.LENGTH_SHORT).show()
        }
    }

    private fun openFile(file: File, mimeType: String) {
        val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeType)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching {
            startActivity(Intent.createChooser(viewIntent, file.name))
        }.onFailure {
            shareFile(file, mimeType, file.name)
        }
    }

    private fun shareFile(file: File, mimeType: String, title: String) {
        val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        runCatching {
            startActivity(Intent.createChooser(shareIntent, title))
        }.onFailure {
            Toast.makeText(this, "无法分享文件: ${it.message}", Toast.LENGTH_SHORT).show()
        }
    }

    private fun openTranslate(text: String) {
        val processIntent = Intent(Intent.ACTION_PROCESS_TEXT).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_PROCESS_TEXT, text)
            putExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, true)
        }
        runCatching {
            startActivity(Intent.createChooser(processIntent, "翻译最新回复"))
        }.onFailure {
            val share = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
            }
            runCatching { startActivity(Intent.createChooser(share, "发送到翻译应用")) }
        }
    }

    private fun triggerBiometricUnlock() {
        val manager = BiometricManager.from(this)
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
            BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL

        val canAuth = manager.canAuthenticate(authenticators)
        if (canAuth != BiometricManager.BIOMETRIC_SUCCESS) {
            // Device has no biometric or lock screen enrolled — unlock smoothly with notice
            viewModel.unlockPrivacy()
            Toast.makeText(this, "当前设备未启用生物识别或锁屏密码，已自动解锁", Toast.LENGTH_SHORT).show()
            return
        }

        val executor = ContextCompat.getMainExecutor(this)
        val prompt = BiometricPrompt(
            this,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    viewModel.unlockPrivacy()
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (errorCode != BiometricPrompt.ERROR_USER_CANCELED && errorCode != BiometricPrompt.ERROR_NEGATIVE_BUTTON) {
                        Toast.makeText(this@MainActivity, errString, Toast.LENGTH_SHORT).show()
                    }
                }
            }
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle("UniMail 隐私锁")
            .setSubtitle("请验证指纹、面容或设备锁屏密码以访问邮箱")
            .setAllowedAuthenticators(authenticators)
            .build()
        prompt.authenticate(info)
    }
}

@Composable
private fun UniMailRootContent(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
    snackbarHostState: SnackbarHostState,
) {
    if (state.isInitializing) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator()
                Text("正在启动本地邮件核心...", style = MaterialTheme.typography.bodyMedium)
            }
        }
        return
    }

    if (state.initError != null) {
        Box(modifier = Modifier.fillMaxSize().padding(24.dp), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Outlined.ErrorOutline, null, tint = MaterialTheme.colorScheme.error, modifier = Modifier.size(44.dp))
                Text("核心初始化失败", style = MaterialTheme.typography.titleLarge)
                Text(state.initError, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        return
    }

    // Full-screen Compose modal when active
    state.composeState?.let { launch ->
        ComposeScreen(
            launch = launch,
            state = state,
            viewModel = viewModel,
            onClose = { viewModel.closeCompose() },
        )
        return
    }

    // Onboarding when no accounts exist
    if (!state.hasAccounts) {
        OnboardingScreen(
            lang = state.lang,
            isBusy = state.isSyncing,
            onAddAccount = { viewModel.openAddAccount() },
            onLoadDemo = { viewModel.loadDemoWorkspace() },
        )
        if (state.showAddAccountSheet) {
            AddAccountSheetHost(state, viewModel)
        }
        return
    }

    // Full-screen Message Detail when a message is open
    if (state.openMessageId != null) {
        BackHandler { viewModel.closeMessageDetail() }
        MessageDetailScreen(
            state = state,
            viewModel = viewModel,
            onBack = { viewModel.closeMessageDetail() },
        )
        return
    }

    val drawerState = rememberDrawerState(DrawerValue.Closed)

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        snackbarHost = { SnackbarHost(snackbarHostState) },
        floatingActionButton = {
            if (state.activeTab == MainTab.INBOX || state.activeTab == MainTab.TODOS) {
                ExtendedFloatingActionButton(
                    onClick = { viewModel.openNewCompose() },
                    icon = { Icon(Icons.Outlined.Edit, contentDescription = null) },
                    text = { Text("写邮件") },
                )
            }
        },
        bottomBar = {
            Column {
                // Undo-Send Countdown Banner
                AnimatedVisibility(visible = state.pendingUndoSend != null) {
                    state.pendingUndoSend?.let { pending ->
                        Surface(
                            color = MaterialTheme.colorScheme.inverseSurface,
                            contentColor = MaterialTheme.colorScheme.inverseOnSurface,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 16.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                Text(
                                    "将在 ${pending.remainingSeconds}s 后发送「${pending.subject}」",
                                    style = MaterialTheme.typography.bodySmall,
                                    modifier = Modifier.weight(1f),
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    TextButton(onClick = { viewModel.cancelPendingUndoSend() }) {
                                        Text("撤回", color = MaterialTheme.colorScheme.inversePrimary, fontWeight = FontWeight.Bold)
                                    }
                                    TextButton(onClick = { viewModel.flushPendingUndoSendNow() }) {
                                        Text("立即发", color = MaterialTheme.colorScheme.inverseOnSurface)
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom Navigation Bar: 收件箱 / 待办 / 工具 / 设置
                NavigationBar {
                    NavigationBarItem(
                        selected = state.activeTab == MainTab.INBOX,
                        onClick = { viewModel.selectTab(MainTab.INBOX) },
                        icon = {
                            BadgedBox(
                                badge = {
                                    if (state.bootstrap.counts.inboxUnread > 0) {
                                        Badge { Text(state.bootstrap.counts.inboxUnread.coerceAtMost(99).toString()) }
                                    }
                                }
                            ) {
                                Icon(Icons.Outlined.Inbox, contentDescription = "收件箱")
                            }
                        },
                        label = { Text("收件箱") },
                    )
                    NavigationBarItem(
                        selected = state.activeTab == MainTab.TODOS,
                        onClick = { viewModel.selectTab(MainTab.TODOS) },
                        icon = {
                            BadgedBox(
                                badge = {
                                    if (state.bootstrap.counts.todos > 0) {
                                        Badge { Text(state.bootstrap.counts.todos.toString()) }
                                    }
                                }
                            ) {
                                Icon(Icons.Outlined.TaskAlt, contentDescription = "待办")
                            }
                        },
                        label = { Text("待办") },
                    )
                    NavigationBarItem(
                        selected = state.activeTab == MainTab.TOOLS,
                        onClick = { viewModel.selectTab(MainTab.TOOLS) },
                        icon = { Icon(Icons.Outlined.GridView, contentDescription = "工具") },
                        label = { Text("工具") },
                    )
                    NavigationBarItem(
                        selected = state.activeTab == MainTab.SETTINGS,
                        onClick = { viewModel.selectTab(MainTab.SETTINGS) },
                        icon = { Icon(Icons.Outlined.Settings, contentDescription = "设置") },
                        label = { Text("设置") },
                    )
                }
            }
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
        ) {
            when (state.activeTab) {
                MainTab.INBOX, MainTab.TODOS -> InboxScreen(
                    state = state,
                    viewModel = viewModel,
                    drawerState = drawerState,
                    onOpenMessage = { msg -> viewModel.openMessage(msg.id) },
                    onCompose = { viewModel.openNewCompose() },
                )
                MainTab.TOOLS -> ToolsHubScreen(
                    state = state,
                    viewModel = viewModel,
                    onOpenMessageById = { msgId -> viewModel.openMessage(msgId) },
                )
                MainTab.SETTINGS -> SettingsScreen(
                    state = state,
                    viewModel = viewModel,
                )
            }
        }
    }

    if (state.showAddAccountSheet) {
        AddAccountSheetHost(state, viewModel)
    }
}

@Composable
private fun AddAccountSheetHost(
    state: UniMailUiState,
    viewModel: UniMailViewModel,
) {
    AddAccountSheet(
        lang = state.lang,
        presets = state.bootstrap.presets,
        editingAccount = state.editingAccount,
        detectedPreset = state.detectedPreset,
        oauthBusy = state.oauthBusy,
        connectionTestBusy = state.connectionTestBusy,
        connectionTestResult = state.connectionTestResult,
        onDetectProvider = { viewModel.detectProviderForEmail(it) },
        onStartOAuth = { pid, cid, csec, onDone -> viewModel.startOAuthLogin(pid, cid, csec, onDone) },
        onTestConnection = { acc, pwd, tok -> viewModel.testAccountConnection(acc, pwd, tok) },
        onSaveAccount = { acc, pwd, bundle -> viewModel.saveAccount(acc, pwd, bundle) },
        onUpdateAccountMeta = { id, name, color, sig -> viewModel.updateAccountMeta(id, name, color, sig) },
        onDeleteAccount = { viewModel.deleteAccount(it) },
        onDismiss = { viewModel.closeAddAccount() },
    )
}

@Composable
private fun PrivacyLockOverlay(
    onRequestUnlock: () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .safeDrawingPadding(),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp),
            modifier = Modifier.padding(32.dp),
        ) {
            Image(
                painter = painterResource(id = R.drawable.unimail_logo),
                contentDescription = "UniMail Logo",
                modifier = Modifier
                    .size(72.dp)
                    .clip(RoundedCornerShape(18.dp)),
            )
            Text("UniMail 已锁定", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(
                "已开启生物识别隐私保护，请验证身份继续查看邮件。",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Button(
                onClick = onRequestUnlock,
                shape = RoundedCornerShape(14.dp),
            ) {
                Icon(Icons.Outlined.Fingerprint, contentDescription = null)
                Spacer(Modifier.width(8.dp))
                Text("验证生物识别解锁")
            }
        }
    }
}
