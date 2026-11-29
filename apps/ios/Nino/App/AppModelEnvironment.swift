// SPDX-License-Identifier: AGPL-3.0-only
// Copyright (C) 2026 Nino contributors

import SwiftUI

extension AppModel {
    /// Uygulamanın tek modeli (açılışta atanır). Yalnız sayfalara açıkça vermek için.
    static weak var current: AppModel?
}

extension View {
    /// Açılan sayfaya (sheet / tam ekran) uygulama modelini açıkça verir.
    ///
    /// 4.5.0 (42) TestFlight çökme kayıtları: "Nino'ya Sor" sayfası `@EnvironmentObject` modelini bulamadı
    /// (`EnvironmentObject.error()`, AskNinoSheet), 4.0.5'te tam ekran altyazı da aynı yerden düştü. Sayfa, sunan
    /// görünümün ortamını her zaman almıyor (Mac'te iPad uygulaması). Model artık her sayfaya elle veriliyor.
    @ViewBuilder func withAppModel() -> some View {
        if let model = AppModel.current { environmentObject(model) } else { self }
    }
}
