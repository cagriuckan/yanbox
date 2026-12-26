# Öğrenilenler

## Ekran ve pencere

- Kapak kapalıyken macOS MacBook ekranını listelemez; panel denemeleri için kapak açık olmalı.
- Ekran numaraları bağlantıdan bağlantıya değişir, bu yüzden seçim ekranın UUID'siyle saklanır.
- Panel klavye odağı almaz. İlk tıklamanın çalışması için `acceptsFirstMouse` açık olmalı.
- `CGVirtualDisplay` belgelenmemiş bir API. Sınıfları macOS 27.2'de var, ekran oluşturmak henüz denenmedi. macOS
  güncellemesiyle bozulabilir.

## Claude Code oturumları

- Son `assistant` kaydının `stop_reason` değeri `tool_use` değilse sıra kullanıcıdadır.
- Uzun süren komutlar günlüğe yazmaz: 10 dakika sessiz kalan oturum "Boşta" görünür.
- Günlük biçimi Claude Code'un iç ayrıntısı, sürümle değişebilir.

## SwiftUI ve derleme

- `@ViewBuilder` özelliğine doğrudan verilen `.frame` her alt görünüme ayrı uygulanır; önce `VStack` içine al.
- Uzun aritmetik ifadeler "unable to type-check" hatası verir; parçalara böl.
- `CGRect(x:y:width:height:)` için `import CoreGraphics` gerekir, `Foundation` yetmedi.

## Deneme yöntemi

- Görünüm: `--snapshot` ile PNG üretip bak. `screencapture` bu ortamda pencere görüntüsü alamadı.
- Tıklama ve sürükleme: kaynağı geçici bir klasöre kopyala, ayrı bir `UserDefaults` alanı ver, `NSApp.postEvent` ile fare
  olayı gönder, ayarları yazdır. Kullanıcının faresine ve düzenine dokunmaz.
- Yerleşimi değiştirince satır sayısı ve düğmelerin yeri de değişir; tıklama noktasını yeniden hesapla.
- `BentoLayout` testleri binlerce boyut karışımını boşluk ve çakışma için tarar; kuralı değiştirince mutlaka çalıştır.
