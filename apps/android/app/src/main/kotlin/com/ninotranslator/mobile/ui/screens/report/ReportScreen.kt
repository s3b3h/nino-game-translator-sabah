// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.report

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.support.AppLog
import com.ninotranslator.mobile.support.DeviceSummary
import com.ninotranslator.mobile.support.Findings
import com.ninotranslator.mobile.support.HealthFeed
import com.ninotranslator.mobile.support.ImageShrink
import com.ninotranslator.mobile.support.ReportSender
import com.ninotranslator.mobile.ui.components.NinoScreen
import com.ninotranslator.mobile.ui.components.NinoTextField
import com.ninotranslator.mobile.ui.components.NinoTopBar
import com.ninotranslator.mobile.ui.components.PrimaryButton
import com.ninotranslator.mobile.ui.navigation.NinoNavigator
import com.ninotranslator.mobile.ui.screens.Screens
import com.ninotranslator.mobile.ui.screens.SmallNote
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Hata Bildir (Mac ile aynı): tek yazı kutusu, foto ekleme (+) ve Gönder. Nino'nun bulguları, cihaz özeti ve uygulama
 * kayıtları kendiliğinden eklenir (ekranda gösterilmez).
 */
@Composable
fun ReportScreen(nav: NinoNavigator) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { HealthFeed.ensureStarted(context) }
    var text by rememberSaveable { mutableStateOf("") }
    val photos = remember { mutableStateListOf<ByteArray>() }
    var loadingPhotos by remember { mutableStateOf(0) }
    var photoFailed by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<ReportSender.Result?>(null) }
    val thanks = stringResource(R.string.sheet_report_thanks)

    val picker = rememberPhotoPicker({ MAX_PHOTOS - photos.size }) { uris ->
        loadingPhotos += uris.size
        uris.forEach { uri ->
            scope.launch {
                val b = withContext(Dispatchers.IO) { ImageShrink.jpeg(context, uri, ImageShrink.REPORT_BYTES) }
                if (b != null && photos.size < MAX_PHOTOS) photos += b else if (b == null) photoFailed = true
                loadingPhotos--
            }
        }
    }

    fun send() {
        if (sending) return
        sending = true; error = null
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                val findings = Findings.section(HealthFeed.input.value, System.currentTimeMillis())
                val body = ReportSender.buildBody(ReportSender.composeText(text, findings), "", AppLog.collect(),
                    DeviceSummary.line(), photos.toList())
                ReportSender.send(body)
            }
            sending = false
            if (result == ReportSender.Result.SENT) {
                Screens.toast(context, thanks, long = true)
                nav.back()
            } else error = result
        }
    }

    NinoScreen(
        topBar = { NinoTopBar(onBack = nav::back, title = stringResource(R.string.set_section_report)) },
        bottom = {
            PrimaryButton(stringResource(if (sending) R.string.sheet_report_sending else R.string.sheet_report_send), ::send,
                enabled = !sending && loadingPhotos == 0 && (text.isNotBlank() || photos.isNotEmpty()))
        },
    ) {
        NinoTextField(text, { text = it.take(ReportSender.MAX_TEXT) }, stringResource(R.string.sheet_report_placeholder),
            singleLine = false, minLines = 6, enabled = !sending)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            photos.forEachIndexed { i, p ->
                PhotoThumb(p, 84.dp, 14.dp, stringResource(R.string.report_remove_photo)) { photos.removeAt(i) }
            }
            if (photos.size + loadingPhotos < MAX_PHOTOS) {
                AddPhotoBox(84.dp, stringResource(R.string.report_add_photo)) { photoFailed = false; picker.pick(MAX_PHOTOS - photos.size) }
            }
        }
        if (photoFailed) SmallNote(stringResource(R.string.report_photo_failed), color = com.ninotranslator.mobile.ui.theme.ninoColors.Warning)
        error?.let {
            SmallNote(stringResource(when (it) {
                ReportSender.Result.RATE_LIMITED -> R.string.sheet_report_error_daily_limit
                ReportSender.Result.TOO_LARGE -> R.string.sheet_report_error_too_large
                ReportSender.Result.INVALID -> R.string.sheet_report_error_server
                // Gönderilemedi (çoğunlukla bağlantı yok).
                else -> R.string.sheet_report_error_offline
            }), color = com.ninotranslator.mobile.ui.theme.ninoColors.Warning)
        }
        SmallNote(stringResource(R.string.sheet_report_footer))
    }
}

private const val MAX_PHOTOS = 3
