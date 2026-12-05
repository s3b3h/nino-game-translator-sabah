// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import com.ninotranslator.mobile.support.DownloadCounter
import kotlinx.coroutines.delay
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
import android.view.OrientationEventListener
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Fullscreen
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.HomeStyle
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.tv.TvAppVersions
import com.ninotranslator.mobile.tv.install.TvInstallers
import com.ninotranslator.mobile.tv.install.TvUpdateAction
import com.ninotranslator.mobile.tv.install.TvUpdatePlan
import com.ninotranslator.mobile.ui.screens.tvinstall.TvInstallSession
import com.ninotranslator.mobile.ui.PhoneSubtitleActivity
import com.ninotranslator.mobile.ui.components.stageSurface
import com.ninotranslator.mobile.ui.navigation.NinoNavigator
import com.ninotranslator.mobile.ui.navigation.Routes
import com.ninotranslator.mobile.ui.shell.AppSession
import com.ninotranslator.mobile.ui.shell.RobotLayout
import com.ninotranslator.core.update.UpdateDecision
import com.ninotranslator.mobile.update.AppUpdateActions
import com.ninotranslator.mobile.update.AppUpdateFeed
import com.ninotranslator.mobile.update.ApkUpdateState
import com.ninotranslator.mobile.ui.shell.rememberTranslationStarter

private enum class TourKey { START, STATUS, TRANSLATION, PROFILE }

/** Ana ekran (ekranlar-1 §7): ortak kabuk, Salon ya da kaydırmalı görünüm, güncelleme kartları, tur. */
@Composable
fun HomeScreen(nav: NinoNavigator, splashRunning: Boolean) {
    val context = LocalContext.current
    val model = rememberHomeModel()
    val starter = rememberTranslationStarter()
    val tvNotice by TvAppVersions.state.collectAsState()
    val tvSession by TvInstallSession.state.collectAsState()
    val samsungSignIn by TvInstallers.current.samsungSignInUrl.collectAsState()
    // Karttan başlayan Samsung kurulumu giriş isterse giriş sayfası kurulum ekranında açılır.
    LaunchedEffect(samsungSignIn) {
        val card = tvSession.card
        if (samsungSignIn != null && tvSession.running && card != null) nav.open(Routes.tvInstall(card.host))
    }
    val cameraMissing by AppSession.cameraPermissionMissing.collectAsState()
    // Kart son bilinen duyurudan ve GitHub denetiminden hesaplanır (AppUpdateFeed); ağ yoksa son bilinen değer.
    val appOffer by AppUpdateFeed.offer.collectAsState()
    val tvRelease by AppUpdateFeed.tv.collectAsState()
    val apkState by (AppUpdateActions.apk?.state ?: remember { kotlinx.coroutines.flow.MutableStateFlow<ApkUpdateState>(ApkUpdateState.Idle) }).collectAsState()
    val playState by AppUpdateActions.play.state.collectAsState()
    // Bildirimden açıldıysa güncelleme hemen başlar.
    val pendingStart by AppSession.pendingUpdateStart.collectAsState()
    LaunchedEffect(pendingStart, appOffer) {
        val o = appOffer
        if (pendingStart && o != null) { AppSession.pendingUpdateStart.value = false; AppUpdateActions.start(context, o) }
    }
    val bounds = remember { mutableStateMapOf<TourKey, Rect>() }
    val keyGame = rememberKeySuggestionGame(model)

    val hint = rememberPlugHintState()
    fun toggle() = when {
        model.running -> starter.stop()
        model.paired -> starter.start()
        else -> nav.lockedTap()
    }
    // Fişe her dokunuş/sürükleme balonu 2 sn gösterir (Mac `togglePlug`).
    fun togglePlug() { hint.plugUsed(); toggle() }
    val openFull = { PhoneSubtitleActivity.open(context) }

    // Ortadaki güncelleme durumu (Mac §6.3): elle yeniden bakma bu ekranda tutulur.
    val scope = rememberCoroutineScope()
    var checking by remember { mutableStateOf(false) }
    var checkedNow by remember { mutableStateOf(false) }
    val update = HomeStripText.updateCenter(
        downloading = apkState is ApkUpdateState.Downloading,
        newVersion = appOffer?.version,
        tvOutdated = !model.running && (tvNotice ?: tvSession.card) != null,
        checking = checking,
        checked = checkedNow || Nino.appUpdate.release != null,
        tvCurrent = model.live.connectedTvs > 0,
    )
    val updateActions = UpdateCenterActions(
        onUpdate = { appOffer?.let { AppUpdateActions.start(context, it) } },
        onTvUpdate = { (tvNotice ?: tvSession.card)?.let { nav.open(Routes.tvInstall(it.host)) } },
        onCheck = {
            if (!checking) scope.launch {
                checking = true
                val began = System.currentTimeMillis()
                runCatching { AppUpdateFeed.fetch(context, force = true) }
                delay((700 - (System.currentTimeMillis() - began)).coerceAtLeast(0))
                checkedNow = true
                checking = false
            }
        },
    )

    RotateToFullScreen(enabled = model.running && model.phoneOutput, onOpen = openFull)
    // Toplam indirme sayısı: açılışta ve ana ekran açıkken en çok 10 dakikada bir.
    LaunchedEffect(Unit) {
        while (true) { DownloadCounter.refresh(); delay(DownloadCounter.INTERVAL_MS) }
    }

    LightSystemBarIcons()
    val drift = rememberBackgroundDrift()
    // Mac gibi koyu ana ekran: zemin kenardan kenara, içerik güvenli alanda; şerit altta sabit, ortası kayar.
    Box(Modifier.fillMaxSize().homeBackground(drift)) {
        BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
            val side = HomeLayout.sidePadding(maxWidth.value).dp
            Column(
                Modifier.widthIn(max = HomeLayout.MAX_CONTENT_WIDTH.dp + side * 2).fillMaxSize()
                    .padding(start = side, end = side, top = 8.dp, bottom = 4.dp),
            ) {
                HomeTopBar(actions = {
                    HomeRoundButton(Icons.Filled.History, stringResource(R.string.history), { nav.open(Routes.HISTORY) })
                    HomeRoundButton(Icons.Filled.Settings, stringResource(R.string.settings), { nav.open(Routes.SETTINGS) })
                    HomeRoundButton(Icons.Filled.Person, stringResource(R.string.profile), { nav.open(Routes.PROFILE) },
                        Modifier.onGloballyPositioned { bounds[TourKey.PROFILE] = it.boundsInRoot() })
                })
                Spacer(Modifier.height(8.dp))
                BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                    val viewport = maxHeight
                    val contentWidth = maxWidth
                    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                        // Üstte kartlar, ortada sahne (kalan alanın ortasında), altta robota yer; sığmazsa kayar.
                        Column(Modifier.fillMaxWidth().heightIn(min = viewport), verticalArrangement = Arrangement.SpaceBetween) {
                            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                // Güncelleme kartları en üstte: önce TV (çeviri sürerken kurulum yok), sonra telefon.
                                if (!model.running) {
                                    (tvNotice ?: tvSession.card)?.let { n ->
                                        val phase = TvUpdatePlan.phase(n.host, tvSession.request?.address, tvSession.running, tvSession.step,
                                            tvSession.result, tvSession.error, tvSession.sent, tvSession.total)
                                        TvUpdateCard(n, phase, important = UpdateDecision.tvImportant(n.tvVersion, tvRelease),
                                            onInstall = {
                                                when (val a = TvUpdatePlan.action(n, TvInstallers.current.hasLgKey(n.host))) {
                                                    is TvUpdateAction.Direct -> TvInstallSession.start(a.request, card = n)
                                                    is TvUpdateAction.OpenScreen -> nav.open(Routes.tvInstall(a.host))
                                                }
                                            },
                                            onContinue = { nav.open(Routes.tvInstall(n.host)) },
                                            onClose = { TvInstallSession.clearFinished() })
                                    }
                                }
                                appOffer?.let { o ->
                                    AppUpdateCard(o, apkState, playState, onUpdate = { AppUpdateActions.start(context, o) },
                                        onDismiss = { AppUpdateFeed.dismiss(context) })
                                }
                                // Tanınan oyun kütüphanede değil ve anahtar yok: küçük öneri (oyun başına kapatılabilir).
                                keyGame?.let { g ->
                                    KeySuggestionCard(g, onOpen = { AppSession.openApiKeys = true; nav.open(Routes.SETTINGS) },
                                        onDismiss = { dismissKeySuggestion(g) })
                                }
                            }
                            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                val startPlaced = Modifier.onGloballyPositioned { bounds[TourKey.START] = it.boundsInRoot() }
                                if (model.style == HomeStyle.LIVING_ROOM) {
                                    // Tablette sahne kalan yüksekliğe sığar, ortalanır.
                                    val sceneWidth = HomeLayout.sceneWidth(contentWidth.value, viewport.value - 150f).dp
                                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                                        LivingRoomHome(model, ::togglePlug, openFull, { starter.startDemo() }, !splashRunning, hint,
                                            startPlaced, Modifier.width(sceneWidth))
                                    }
                                } else {
                                    ToggleHome(model, nav, starter::start, starter::stop, openFull, { starter.startDemo() }, startPlaced)
                                }
                                val error = model.live.errorText ?: if (cameraMissing) stringResource(R.string.capture_no_permission) else null
                                error?.let { HomeWarning(it) }
                            }
                            // Robot artık şeridin içinde; kayan içeriğin sonunda yalnız küçük bir boşluk.
                            Spacer(Modifier.height(12.dp))
                        }
                    }
                }
                // Alt şerit (Mac §6): kaynak, TV, çeviri; ortada güncelleme durumu. Robot ölçülen yüksekliğin üstünde durur.
                val density = LocalDensity.current
                Box(Modifier.fillMaxWidth().onSizeChanged { AppSession.homeStripHeightDp.value = with(density) { it.height.toDp().value } }) {
                    HomeStrip(
                        model, update, updateActions,
                        onRobot = { nav.open(Routes.ASK_NINO) },
                        onSource = nav::openConsoleShortcut,
                        onTv = { if (model.tvSetUp) nav.open(Routes.TARGET) else nav.open(Routes.tvInstall()) },
                        onTranslation = { nav.open(Routes.SETTINGS) },
                        onStatusPlaced = { bounds[TourKey.STATUS] = it.boundsInRoot() },
                        onTranslationPlaced = { bounds[TourKey.TRANSLATION] = it.boundsInRoot() },
                    )
                }
            }
        }

        // Oyun odasının adı: ilk kurulumda ya da bu özelliği getiren güncellemeden sonra bir kez (TR ve Arapça bölgeler).
        var askRoom by remember {
            mutableStateOf(RoomSign.shouldAsk(Nino.settings.roomNameAsked, RoomSign.eligible(
                java.util.Locale.getDefault().country, Nino.settings.uiLanguageTag, java.util.Locale.getDefault().language)))
        }
        if (askRoom && !splashRunning) RoomNameDialog(onDone = { askRoom = false })

        if (!model.tourShown && !splashRunning && !askRoom) {
            val living = model.style == HomeStyle.LIVING_ROOM
            val steps = listOf(
                // 1. adım ekranda görünen başlatma denetimine göre: Salon'da fiş/priz, kaydırmalı düzende çubuk.
                TourStep(bounds[TourKey.START], stringResource(if (living) R.string.tour_plug_title else R.string.tour1_title),
                    stringResource(if (living) R.string.tour_plug_body else R.string.tour1_body)),
                TourStep(bounds[TourKey.STATUS], stringResource(R.string.tour_strip_title), stringResource(R.string.tour_strip_body)),
                TourStep(bounds[TourKey.TRANSLATION], stringResource(R.string.tour_translation_title),
                    stringResource(R.string.tour_translation_body)),
                TourStep(bounds[TourKey.PROFILE], stringResource(R.string.tour4_title), stringResource(R.string.tour4_body)),
            )
            TourOverlay(steps, onFinish = { Nino.settings.tourShown = true })
        }
    }
}

/** Salon görünümü (Mac §4.1): sahne, balon sahnenin içinde; telefona özgü tam ekran hapı, demo ve döndürme ipucu. */
@Composable
private fun LivingRoomHome(
    model: HomeModel,
    onToggle: () -> Unit,
    onFullScreen: () -> Unit,
    onDemo: () -> Unit,
    showReady: Boolean,
    hint: PlugHintState,
    startPlaced: Modifier,
    modifier: Modifier = Modifier,
) {
    Column(modifier) {
        if (model.roomName != null) {
            RoomSignBar(model)
            Spacer(Modifier.height(6.dp))
        }
        LivingRoomScene(model, onToggle, showReady, hint, startPlaced)
        AnimatedVisibility(model.running, enter = fadeIn(), exit = fadeOut()) {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.End) { FullScreenPill(onFullScreen) }
        }
        if (!model.paired && !model.running) {
            Spacer(Modifier.height(14.dp))
            DemoTryButton(onDemo)
        }
        if (model.running && model.phoneOutput) {
            Spacer(Modifier.height(14.dp))
            RotateHint()
        }
    }
}

/** Kaydırmalı ana ekran ("Cam düğme", Mac §5.1): sahne kartı, tuş, kapalıyken açıklama. */
@Composable
private fun ToggleHome(
    model: HomeModel,
    nav: NinoNavigator,
    onStart: () -> Unit,
    onStop: () -> Unit,
    onFullScreen: () -> Unit,
    onDemo: () -> Unit,
    startPlaced: Modifier,
) {
    Column(Modifier.fillMaxWidth()) {
        StageCardLive(model, onFullScreen)
        Spacer(Modifier.height(22.dp))
        SlideToggle(model, onLocked = nav::lockedTap, onStart = onStart, onStop = onStop, modifier = startPlaced)
        AnimatedVisibility(!model.running, enter = fadeIn(), exit = fadeOut()) {
            Column { Spacer(Modifier.height(16.dp)); SwitchDescription() }
        }
        if (model.status == HomeStatus.NOT_PAIRED) {
            Spacer(Modifier.height(12.dp))
            DemoTryButton(onDemo)
        }
        AnimatedVisibility(model.status == HomeStatus.LIVE && model.phoneOutput, enter = fadeIn(), exit = fadeOut()) {
            Column { Spacer(Modifier.height(14.dp)); RotateHint() }
        }
    }
}

/** Kaydırmalı ekranın sahne kartı (§7.3.1). */
@Composable
private fun StageCardLive(model: HomeModel, onFullScreen: () -> Unit) {
    val live = model.status == HomeStatus.LIVE
    val tapToFull = live && model.phoneOutput
    Box(
        Modifier.fillMaxWidth().heightIn(min = 196.dp).stageSurface()
            .let { if (tapToFull) it.clickable(role = Role.Button, onClick = onFullScreen) else it },
    ) {
        AnimatedContent(live, transitionSpec = { fadeIn(tween(400)) togetherWith fadeOut(tween(250)) }, label = "stage") { isLive ->
            if (isLive) {
                Box(Modifier.fillMaxWidth().height(196.dp)) { LiveTvScreen(model) }
            } else {
                val reason = model.live.connectReason?.takeIf { model.status == HomeStatus.CONNECTING && it != model.live.errorText }
                Box(Modifier.fillMaxWidth().heightIn(min = 196.dp), contentAlignment = Alignment.Center) {
                    if (reason != null) {
                        Text(reason, Modifier.padding(horizontal = 22.dp, vertical = 18.dp), textAlign = TextAlign.Center,
                            style = TextStyle(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.85f)))
                    } else {
                        Text(stringResource(if (model.status == HomeStatus.CONNECTING) R.string.home_connecting else R.string.home_stage_idle),
                            Modifier.padding(horizontal = 22.dp, vertical = 24.dp), textAlign = TextAlign.Center,
                            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Medium, color = Color.White.copy(alpha = 0.42f)))
                    }
                }
            }
        }
        AnimatedVisibility(tapToFull, Modifier.align(Alignment.TopEnd).padding(12.dp),
            enter = fadeIn(tween(300)), exit = fadeOut(tween(200))) {
            val pill = RoundedCornerShape(50)
            Row(
                Modifier.shadow(12.dp, pill).clip(pill)
                    .background(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.26f), Color.White.copy(alpha = 0.10f))))
                    .border(1.dp, Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.55f), Color.White.copy(alpha = 0.12f))), pill)
                    .clickable(role = Role.Button, onClick = onFullScreen)
                    .padding(start = 12.dp, end = 14.dp, top = 8.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(Icons.Filled.Fullscreen, null, Modifier.size(20.dp), tint = Color.White)
                Spacer(Modifier.width(6.dp))
                Text(stringResource(R.string.home_full_screen), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Color.White)
            }
        }
    }
}

/**
 * Yan çevirince tam ekran (§7.4.3): telefon bir kez dik tutulunca kurulur; yan duruma geçip 0,7 sn kalırsa ve
 * uygulama öndeyse [onOpen]; açılınca kurulum düşer.
 */
@Composable
private fun RotateToFullScreen(enabled: Boolean, onOpen: () -> Unit) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val open by rememberUpdatedState(onOpen)
    DisposableEffect(enabled) {
        if (!enabled) return@DisposableEffect onDispose { }
        var armed = false
        var sidewaysSince = 0L
        val listener = object : OrientationEventListener(context) {
            override fun onOrientationChanged(deg: Int) {
                if (deg == ORIENTATION_UNKNOWN) return
                // Tam ekran (ya da başka pencere) öndeyken kurulmaz: dönünce telefon önce yeniden dik gelmeli.
                if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) { armed = false; sidewaysSince = 0L; return }
                val upright = deg <= 25 || deg >= 335
                val sideways = deg in 65..115 || deg in 245..295
                val now = System.currentTimeMillis()
                when {
                    upright -> { armed = true; sidewaysSince = 0L }
                    sideways && armed -> {
                        if (sidewaysSince == 0L) sidewaysSince = now
                        else if (now - sidewaysSince >= 700 && lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                            armed = false
                            sidewaysSince = 0L
                            open()
                        }
                    }
                    else -> sidewaysSince = 0L
                }
            }
        }
        if (listener.canDetectOrientation()) listener.enable()
        onDispose { listener.disable() }
    }
}
