# Mimari

SwiftPM paketi, macOS 14+, dış bağımlılık yok.

| Yer | Görevi |
|---|---|
| `Sources/YanboxCore` | Arayüzsüz mantık; testler burayı sınar |
| `DisplayPicker.swift` | Panelin hangi ekranda duracağı, ne zaman gizleneceği |
| `BentoLayout.swift` | Kartların yerleşimi ve boşluk doldurma |
| `Metrics.swift` | İşlemci, bellek, disk, ağ, pil, işlemler |
| `ClaudeSessions.swift` | `~/.claude/projects` günlüklerinden oturum durumu |
| `Sources/Yanbox` | Uygulama |
| `App.swift` | Başlangıç, panel penceresi, menü çubuğu, `--snapshot` |
| `Model.swift` | Kart türleri, örnekleme (`Sampler`), ekrandaki veri, `AppSettings` |
| `DashboardView.swift` | Kartlar, ızgara, özelleştirme modu |

## Akış

`Sampler` 2 saniyede bir ölçer (disk, işlemler ve oturumlar 6 saniyede bir) → `DashboardModel` → SwiftUI kartları.
Panel gizliyken ölçüm durur. Ayarlar `UserDefaults` içinde.

## Yerleşim kuralı

1. Kartlar sırayla ilk boş yere konur.
2. Kalan boşluğa önce boyutu otomatik kartlar büyür, gerekirse boyutu seçilmiş olanlar.
3. Yine boşluk kalırsa son çift yüksek kart tek satıra iner.

## Kart eklemek

`CardKind`'a durum, başlık ve simge ekle → veriyi `Sample` ve `DashboardModel`'e bağla → `CardView.content`'e görünümü yaz
→ `DashboardModel.demo()`'ya örnek veri koy. Eski düzeni kayıtlı kullanıcılarda yeni kart kendiliğinden sona eklenir.

## Gizlilik

Uygulama ağ isteği yapmaz. Claude kartı mesaj metni göstermez veya saklamaz; yalnızca klasör adı ve durum tutulur.
Bunu bozan bir özellik (hava durumu gibi) README'deki gizlilik bölümünü de değiştirmeli.
