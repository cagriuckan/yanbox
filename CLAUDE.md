# Yanbox

MacBook'un kendi ekranını, harici monitörle çalışırken canlı kart paneline çeviren yerel macOS uygulaması (Swift, MIT).
Kullanıcıyla Türkçe konuş. Kod, kod yorumları ve README İngilizce; `brain/` Türkçe.

## Komutlar

- `swift test`: testler
- `scripts/build-app.sh`: `dist/Yanbox.app` üretir
- `swift run Yanbox --window`: paneli normal pencerede açar
- `swift run Yanbox --snapshot <dosya.png>`: demo verisiyle görüntü (`--edit` özelleştirme modu, `--live` gerçek veri)

`--live` görüntüsü gerçek proje adlarını içerir: depoya koyma.

## Proje hafızası (`brain/`)

Bu projenin ikinci beyni. Güncel durum aşağıda kendiliğinden yüklenir; diğer notları konu gerektirdiğinde oku:

- `brain/kararlar.md`: ne seçildi, neden. **Bir yönü değiştirmeden veya yeniden önermeden önce oku.**
- `brain/mimari.md`: kodun haritası. Koda dokunmadan önce oku.
- `brain/ogrenilenler.md`: tuzaklar ve deneme yöntemleri. Derleme, test veya ekran işinden önce oku.
- `brain/fikirler.md`: yapılmamış fikirler ve elenenler.

Anlamlı bir iş bitince, kullanıcı istemeden:

1. `brain/durum.md` dosyasını yeniden yaz: yalnızca şu anki hâl, geçmiş değil.
2. Kullanıcı bir yön seçtiyse `kararlar.md`, beklenmedik bir şey öğrenildiyse `ogrenilenler.md` dosyasına ekle.
3. Yapı değiştiyse `mimari.md` dosyasını düzelt; biten fikri `fikirler.md` dosyasından sil.

Not kuralları: kısa yaz, nedenini söyle, denenmemiş şeyi denenmiş gibi yazma. Yeni not eklemeden önce var olanı güncelle,
yanlış çıkanı sil. Koddan veya git geçmişinden okunabilen ayrıntıyı tekrarlama. Bu depo açık kaynak olacak: kişisel bilgi,
gizli anahtar veya başka projelerin adını yazma.

@brain/durum.md
