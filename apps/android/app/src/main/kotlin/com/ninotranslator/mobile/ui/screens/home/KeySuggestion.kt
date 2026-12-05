// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.home

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Key
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.data.SetupFlow
import com.ninotranslator.mobile.data.SetupStep
import com.ninotranslator.mobile.packs.GameLibrary
import com.ninotranslator.mobile.packs.Packs

/**
 * "Bu oyun kütüphanede yok" önerisinin oyunu (Mac `HomeKeySuggestion`): çeviri sürerken tanınan oyun kütüphanede değilse
 * ve çalışan bir API anahtarı yoksa dolu; aksi halde null. Kural [GameLibrary.keySuggestionGame]'de.
 */
@Composable
fun rememberKeySuggestionGame(model: HomeModel): String? {
    val settings = Nino.settings
    val secrets = Nino.secrets
    val rev by settings.revision.collectAsState()
    val secretRev by secrets.revision.collectAsState()
    val catalog = Packs.catalog
    val packs by catalog.state.collectAsState()
    val game = model.live.game
    // Kütüphane listesi oyun tanınınca ve kullanılan paket değişince yeniden okunur (hizmet yeni oyunun paketini indirmiş
    // olabilir); Ayarlar'daki kartla aynı kaynak.
    LaunchedEffect(game, model.live.packId) { if (game != null) catalog.refresh(force = false) }
    val base = remember(rev, secretRev) {
        val engine = settings.engine
        KeyHintBase(
            setupDone = SetupFlow.next(settings, secrets) == SetupStep.HOME,
            onlineKeyReady = GameLibrary.onlineKeyReady(engine, secrets.apiKey(engine) != null, settings.targetLanguage),
            packsEnabled = settings.packsEnabled, target = settings.targetLanguage, disabled = settings.disabledPacks,
            dismissed = settings.keyHintDismissed,
        )
    }
    return remember(base, packs, game, model.live.demo, model.live.poolFirstGame) {
        GameLibrary.keySuggestionGame(
            game = game, setupDone = base.setupDone, onlineKeyReady = base.onlineKeyReady, demo = model.live.demo,
            poolFirst = model.live.poolFirstGame, loading = packs.loading,
            games = GameLibrary.games(packs.packs + packs.imported, base.packsEnabled, base.target, base.disabled),
            dismissed = base.dismissed,
        )
    }
}

private data class KeyHintBase(
    val setupDone: Boolean,
    val onlineKeyReady: Boolean,
    val packsEnabled: Boolean,
    val target: String,
    val disabled: Set<String>,
    val dismissed: Set<String>,
)

/** Kapatılan oyun bir daha önerilmez. */
fun dismissKeySuggestion(game: String) {
    val s = Nino.settings
    s.keyHintDismissed = s.keyHintDismissed + GameLibrary.key(game)
}

/** Küçük, kapatılabilir öneri kartı (koyu cam). Dokununca [onOpen] (Ayarlar › Çeviri › API anahtarları). */
@Composable
fun KeySuggestionCard(game: String, onOpen: () -> Unit, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(HomeDark.GlassFill).border(1.dp, HomeDark.GlassEdge, shape)
            .clickable(role = Role.Button, onClick = onOpen).padding(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.Filled.Key, null, Modifier.size(20.dp), tint = HomeDark.AccentText)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(stringResource(R.string.key_hint_title), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = HomeDark.AccentText)
            Text(stringResource(R.string.key_hint_detail, GameLibrary.displayName(game)), fontSize = 13.sp, lineHeight = 18.sp,
                color = HomeDark.TextSecondary)
        }
        Box(
            Modifier.size(40.dp).clip(RoundedCornerShape(50)).clickable(role = Role.Button, onClick = onDismiss),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Filled.Close, stringResource(R.string.close), Modifier.size(16.dp), tint = HomeDark.TextSecondary)
        }
    }
}
