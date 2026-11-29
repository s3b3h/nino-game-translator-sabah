// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors
package com.ninotranslator.tv;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;

/**
 * Eski TV uygulaması hâlâ kuruluysa (kimliği farklı olduğu için güncelleme onu kaldırmaz) o da göndericiye eski yoldan
 * bağlanıp kendi altyazısını çizer: aynı satır iki kez, bazen biri altta biri üstte görünür. Nino her açılışta bunu
 * denetler ve kaldırmayı önerir; kaldırma Android'in kendi onay ekranıyla olur.
 */
final class OldApp {
    private static boolean askedThisRun;

    private OldApp() {}

    static boolean installed(Context context) {
        try {
            context.getPackageManager().getPackageInfo(LegacyNames.TV_PACKAGE, 0);
            return true;
        } catch (PackageManager.NameNotFoundException e) {
            return false;
        }
    }

    /** Eski uygulama kuruluysa kaldırmayı sorar (uygulama açık kaldıkça bir kez). Soru gösterildiyse true. */
    static boolean offerRemoval(Activity activity) {
        if (askedThisRun || !installed(activity)) return false;
        askedThisRun = true;
        Metrics.get(activity).errorOnce("tv.oldapp.present");
        AlertDialog dialog = new AlertDialog.Builder(activity, android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle(R.string.old_app_title)
                .setMessage(R.string.old_app_text)
                .setPositiveButton(R.string.old_app_remove, (d, w) -> remove(activity))
                .setNegativeButton(R.string.old_app_later, null)
                .create();
        // Kumandada odak doğrudan "Eskisini kaldır"da; Tamam'a basınca Android'in kaldırma onayı açılır.
        dialog.setOnShowListener(d -> {
            android.widget.Button remove = dialog.getButton(AlertDialog.BUTTON_POSITIVE);
            if (remove != null) remove.requestFocus();
        });
        dialog.show();
        return true;
    }

    private static void remove(Activity activity) {
        Intent uninstall = new Intent(Intent.ACTION_DELETE, Uri.parse("package:" + LegacyNames.TV_PACKAGE));
        try {
            activity.startActivity(uninstall);
        } catch (ActivityNotFoundException | SecurityException refused) {
            // Bazı TV'lerde kaldırma ekranı yok: yol yazılır.
            android.widget.Toast.makeText(activity, R.string.old_app_manual, android.widget.Toast.LENGTH_LONG).show();
        }
    }
}
