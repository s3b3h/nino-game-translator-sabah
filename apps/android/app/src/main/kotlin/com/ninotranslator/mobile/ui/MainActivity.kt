// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import com.ninotranslator.mobile.data.AppLocales
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.data.Settings
import com.ninotranslator.mobile.service.LiveStatus
import com.ninotranslator.mobile.ui.shell.AppSession
import com.ninotranslator.mobile.ui.shell.NinoApp
import com.ninotranslator.mobile.update.AppUpdateActions
import com.ninotranslator.mobile.update.AppUpdateFeed
import com.ninotranslator.mobile.ui.theme.NinoTheme
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

/**
 * Ana pencere: kenardan kenara, dikey, tek örnek (manifestte `singleTask`). Arayüz dili çeviri dilini izler
 * (Android 12 ve altında bağlam sarılır, dil değişince pencere yeniden kurulur).
 */
class MainActivity : ComponentActivity() {
    private var languageListener: AutoCloseable? = null
    private var stoppedAt = 0L

    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(AppLocales.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            languageListener = Nino.settings.addListener { key ->
                if (key == Settings.K.TARGET_LANGUAGE) runOnUiThread { recreate() }
            }
        }
        // §3.6: çeviri sürerken ve "ekranı açık tut" açıkken ekran kararmaz.
        lifecycleScope.launch {
            combine(LiveStatus.state, Nino.settings.watch { it.keepScreenOn }) { s, keep -> s.running && keep }
                .collect { on ->
                    if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
        }
        // Yeni açılış: kapatılan güncelleme kartı yeniden çıkar. Bildirimden gelindiyse güncelleme başlar.
        if (savedInstanceState == null) AppUpdateFeed.newLaunch(this)
        takeUpdateIntent(intent)
        setContent { NinoTheme { NinoApp() } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeUpdateIntent(intent)
    }

    private fun takeUpdateIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(AppUpdateFeed.EXTRA_START, false) == true) {
            intent.removeExtra(AppUpdateFeed.EXTRA_START)
            // Kart bu açılışta kapatılmış olsa da bildirimden gelinince akış başlar.
            AppUpdateFeed.newLaunch(this)
            AppSession.pendingUpdateStart.value = true
        }
    }

    override fun onStart() {
        super.onStart()
        AppUpdateFeed.foreground = true
        // Uygulamaya uzun aradan sonra dönmek de yeni açılış sayılır (Android 12+ geri tuşu etkinliği kapatmaz).
        if (stoppedAt > 0 && System.currentTimeMillis() - stoppedAt >= AppUpdateFeed.RELAUNCH_AFTER_MS) AppUpdateFeed.newLaunch(this)
        stoppedAt = 0
    }

    override fun onResume() {
        super.onResume()
        // Kurulum penceresinden ya da izin sayfasından dönüş.
        AppUpdateActions.resume(this)
    }

    override fun onStop() {
        AppUpdateFeed.foreground = false
        stoppedAt = System.currentTimeMillis()
        super.onStop()
    }

    override fun onDestroy() {
        languageListener?.close()
        languageListener = null
        super.onDestroy()
    }
}
