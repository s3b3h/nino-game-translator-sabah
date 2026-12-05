// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.mobile.ui.screens.settings

import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.SportsEsports
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ninotranslator.core.http.UrlConnectionTransport
import com.ninotranslator.core.translation.AiModels
import com.ninotranslator.core.translation.KeyStatus
import com.ninotranslator.core.translation.OnlineEngines
import com.ninotranslator.core.translation.OnlineService
import com.ninotranslator.mobile.R
import com.ninotranslator.mobile.data.Engine
import com.ninotranslator.mobile.data.Nino
import com.ninotranslator.mobile.packs.GameLibrary
import com.ninotranslator.mobile.packs.Packs
import com.ninotranslator.mobile.service.LiveStatus
import com.ninotranslator.mobile.ui.components.GhostButton
import com.ninotranslator.mobile.ui.components.LanguagePicker
import com.ninotranslator.mobile.ui.components.LanguagePickerStyle
import com.ninotranslator.mobile.ui.components.NinoTextField
import com.ninotranslator.mobile.ui.components.NinoTile
import com.ninotranslator.mobile.ui.components.PrimaryButton
import com.ninotranslator.mobile.ui.components.SecondaryButton
import com.ninotranslator.mobile.ui.components.StatusDot
import com.ninotranslator.mobile.ui.components.TileLabel
import com.ninotranslator.mobile.ui.screens.Screens
import com.ninotranslator.mobile.ui.screens.SmallNote
import com.ninotranslator.mobile.ui.theme.ninoColors
import com.ninotranslator.mobile.ui.theme.NinoType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// Çeviri (Mac ile aynı): kütüphane kartı, çeviri dili, API anahtarları (sağlayıcı akordiyonu, öntanımlı Ücretsiz).

/** Motorun ekrandaki adı. */
fun engineName(context: Context, e: Engine): String = when (e) {
    Engine.FREE -> context.getString(R.string.engine_free_short)
    Engine.DEEPL -> "DeepL"
    Engine.GOOGLE -> "Google Translate"
    Engine.GEMINI -> "Gemini"
    Engine.OPENAI -> "OpenAI"
    Engine.CLAUDE -> "Claude"
}

/** Anahtarı hizmete gerçekten dener (engelleyici). */
fun testApiKey(context: Context, engine: Engine, key: String): KeyStatus {
    val service = OnlineService.of(engine.name) ?: return KeyStatus.INVALID_KEY
    val models = runCatching {
        AiModels.parse(context.assets.open("ai-models.json").bufferedReader().use { it.readText() })
    }.getOrNull()
    val e = OnlineEngines.create(service, key, UrlConnectionTransport, models, Nino.settings.aiModel) ?: return KeyStatus.UNREACHABLE
    return runCatching { e.testKey() }.getOrDefault(KeyStatus.UNREACHABLE)
}

/** [focusApiKeys]: ana ekrandaki anahtar önerisinden gelindi; Gemini satırı açık gelir, kart görünür alana kayar. */
@Composable
fun TranslationSection(focusApiKeys: Boolean = false) {
    WhatToTranslateTile()
    LibraryCard()
    NinoTile {
        TileLabel(stringResource(R.string.set_translation_target_language))
        val rev by Nino.settings.revision.collectAsState()
        val language = remember(rev) { Nino.settings.targetLanguage }
        LanguagePicker(language, { Nino.settings.targetLanguage = it }, Modifier.fillMaxWidth(), style = LanguagePickerStyle.ROW)
        if (language != "tr") SmallNote(stringResource(R.string.nino_translation_language_note))
    }
    ApiKeysCard(focusApiKeys)
}

/**
 * "Nino Game Translator Kütüphanesi Aktif": maskot, kütüphanedeki oyunlar (en çok 8) ve algılanan oyun. Liste
 * [GameLibrary.games]'ten; ana ekrandaki "Bu oyun kütüphanede yok" uyarısı da aynı listeye bakar.
 */
@Composable
private fun LibraryCard() {
    val catalog = Packs.catalog
    val state by catalog.state.collectAsState()
    LaunchedEffect(Unit) { catalog.refresh(force = false) }
    val game by remember { LiveStatus.state.map { it.game }.distinctUntilChanged() }.collectAsState(null)
    val rev by Nino.settings.revision.collectAsState()
    val names = remember(state, rev) {
        val s = Nino.settings
        GameLibrary.names(GameLibrary.games(state.packs + state.imported, s.packsEnabled, s.targetLanguage, s.disabledPacks))
    }
    NinoTile {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Image(painterResource(R.drawable.nino_bot), null, Modifier.size(56.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(stringResource(R.string.set_library_title), style = NinoType.Headline)
                Text(stringResource(R.string.set_library_detail), fontSize = 13.sp, color = ninoColors.InkSecondary)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            names.take(LIBRARY_SHOWN).forEach { name ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Filled.SportsEsports, null, Modifier.size(14.dp), tint = ninoColors.AccentText)
                    Text(name, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = ninoColors.Ink)
                }
            }
            if (names.size > LIBRARY_SHOWN) {
                Text(stringResource(R.string.set_library_more, names.size - LIBRARY_SHOWN), fontSize = 14.sp, color = ninoColors.InkSecondary)
            }
        }
        // Algılanan oyun yalnız bilgi olarak (seçim yok).
        game?.let { g ->
            val all = state.packs + state.imported
            val title = all.firstOrNull { g == it.id || g in it.ids }?.title ?: g
            Text(stringResource(R.string.set_library_now, title), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = ninoColors.AccentText)
        }
    }
}

private const val LIBRARY_SHOWN = 8

private val PROVIDERS = listOf(Engine.GEMINI, Engine.DEEPL, Engine.GOOGLE, Engine.OPENAI, Engine.CLAUDE)

private val KEY_PAGES = mapOf(
    Engine.GEMINI to "https://aistudio.google.com/apikey",
    Engine.OPENAI to "https://platform.openai.com/api-keys",
    Engine.CLAUDE to "https://platform.claude.com/settings/keys",
    Engine.DEEPL to "https://www.deepl.com/pro-api",
    Engine.GOOGLE to "https://console.cloud.google.com/apis/credentials",
)

/** API anahtarları: her sağlayıcı tek satır (ad + durum), dokununca açılır; aynı anda bir tane açık, öntanımlı hepsi kapalı. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ApiKeysCard(focus: Boolean = false) {
    var open by rememberSaveable { mutableStateOf(if (focus) Engine.GEMINI.name else null) }
    val requester = remember { BringIntoViewRequester() }
    if (focus) LaunchedEffect(Unit) { delay(350); requester.bringIntoView() }
    NinoTile(Modifier.bringIntoViewRequester(requester)) {
        TileLabel(stringResource(R.string.set_api_title))
        SmallNote(stringResource(R.string.set_api_message))
        Column {
            PROVIDERS.forEachIndexed { i, engine ->
                if (i > 0) HorizontalDivider(color = ninoColors.BorderStrong)
                ProviderRow(engine, open == engine.name) { open = if (open == engine.name) null else engine.name }
            }
        }
    }
}

@Composable
private fun ProviderRow(engine: Engine, isOpen: Boolean, onToggle: () -> Unit) {
    val context = LocalContext.current
    val settings = Nino.settings
    val secrets = Nino.secrets
    val rev by settings.revision.collectAsState()
    val secretRev by secrets.revision.collectAsState()
    val saved = remember(secretRev) { secrets.apiKey(engine) != null }
    val inUse = remember(rev, secretRev) { saved && settings.engine == engine }
    val scope = rememberCoroutineScope()
    var keyText by remember { mutableStateOf("") }
    var checking by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<KeyStatus?>(null) }
    val name = engineName(context, engine)

    Column {
        Row(
            Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onToggle).padding(vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(name, Modifier.weight(1f), style = NinoType.Headline)
            StatusDot(if (saved) ninoColors.LiveGreen else ninoColors.BorderStrong)
            Text(stringResource(when {
                inUse -> R.string.set_api_in_use
                saved -> R.string.set_api_saved
                else -> R.string.set_api_none
            }), fontSize = 14.sp, color = ninoColors.InkSecondary)
            Icon(if (isOpen) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown, null, tint = ninoColors.InkSecondary)
        }
        AnimatedVisibility(isOpen) {
            Column(Modifier.padding(bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (saved) {
                    Text(stringResource(R.string.set_key_saved), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = ninoColors.Success)
                    when {
                        inUse -> SecondaryButton(stringResource(R.string.set_api_stop), { settings.engine = Engine.FREE })
                        else -> PrimaryButton(stringResource(R.string.set_api_use), { settings.engine = engine })
                    }
                    GhostButton(stringResource(R.string.set_key_remove), {
                        if (settings.engine == engine) settings.engine = Engine.FREE
                        secrets.setApiKey(engine, null)
                    })
                } else {
                    NinoTextField(keyText, { keyText = it.trim(); failure = null },
                        stringResource(if (engine == Engine.DEEPL) R.string.set_key_deepl_placeholder else R.string.set_key_placeholder),
                        secret = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password), enabled = !checking)
                    SecondaryButton(stringResource(if (checking) R.string.set_key_testing else R.string.set_key_save_and_test), {
                        val key = keyText
                        checking = true
                        scope.launch {
                            val status = withContext(Dispatchers.IO) { testApiKey(context, engine, key) }
                            val ok = status.acceptable && withContext(Dispatchers.IO) { secrets.setApiKey(engine, key) }
                            checking = false
                            if (ok) {
                                keyText = ""
                                failure = if (status == KeyStatus.VALID) null else status
                                settings.engine = engine
                            } else {
                                failure = if (status.acceptable) KeyStatus.UNREACHABLE else status
                            }
                        }
                    }, enabled = keyText.isNotBlank() && !checking)
                    KEY_PAGES[engine]?.let { url ->
                        Text(
                            if (engine == Engine.DEEPL) stringResource(R.string.set_key_get_deepl) else stringResource(R.string.set_key_get_key, name),
                            Modifier.clickable(role = Role.Button) { Screens.openUrl(context, url) },
                            fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = ninoColors.AccentText,
                        )
                    }
                }
                failure?.let { f ->
                    Text(stringResource(when (f) {
                        KeyStatus.INVALID_KEY -> R.string.set_engine_bad_key
                        KeyStatus.QUOTA -> R.string.set_engine_quota
                        KeyStatus.MODEL_REJECTED -> R.string.set_engine_model
                        else -> R.string.set_engine_unreachable
                    }, name), fontSize = 14.sp, color = ninoColors.Warning)
                }
            }
        }
    }
}

/**
 * Neyin çevrileceği: "Tümünü çevir" ikisini birden açar/kapatır; biri kapalıysa o da kapalı görünür. Yalnız altyazı ya da
 * yalnız oyun telefonu/haritası isteyen diğerini kapatır (29 Kasım: "telefon/görev çevirisini kapatma seçeneği yok").
 */
@Composable
private fun WhatToTranslateTile() {
    val s = Nino.settings
    val rev by s.revision.collectAsState()
    val subs = remember(rev) { s.translateSubtitles }
    val gta = remember(rev) { s.gtaScreenItems }
    NinoTile {
        LabeledSwitch(stringResource(R.string.settings_translate_all), subs && gta) { s.translateSubtitles = it; s.gtaScreenItems = it }
        HorizontalDivider(color = ninoColors.BorderStrong)
        LabeledSwitch(stringResource(R.string.settings_translate_subtitles), subs) { s.translateSubtitles = it }
        LabeledSwitch(stringResource(R.string.settings_gta_items), gta) { s.gtaScreenItems = it }
        SmallNote(stringResource(R.string.settings_gta_items_note))
    }
}
