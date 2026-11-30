# VolumeDeck

[English](README.md) · Türkçe · [简体中文](README.zh-Hans.md) · [Español](README.es.md) · [हिन्दी](README.hi.md) · [العربية](README.ar.md) · [Français](README.fr.md)

Menü çubuğunda duran küçük bir macOS uygulaması: o an ses çıkaran uygulamaları listeler ve her birini ayrı ayrı kısmanı ya da susturmanı sağlar.

## Gereksinimler

- macOS 14.2 veya üstü
- Xcode komut satırı araçları (Swift araç zinciri)

## Derleme ve kurulum

```sh
./build.sh            # build/VolumeDeck.app üretir ve imzalar
./build.sh --install  # ayrıca ~/Applications klasörüne kurar ve açar
```

İmza kimliği, anahtarlıktaki ilk "Apple Development" kimliğidir ya da `VOLUMEDECK_SIGN_ID` ile verilen kimliktir. Hiçbiri bulunmazsa ad-hoc imza kullanılır; bu durumda izinler her derlemede sıfırlanabilir.

Farklı bir bundle ID için `VOLUMEDECK_BUNDLE_ID` ver (varsayılan `app.volumedeck.VolumeDeck`).

## İzin

İlk kullanımda macOS "Sistem Ses Kaydı" iznini sorar. İzin olmadan uygulamalar kısılamaz. Kısılan uygulamadan ses gelmiyorsa Sistem Ayarları > Gizlilik ve Güvenlik > Ekran ve Sistem Sesi Kaydı bölümünden VolumeDeck için izin ver.

## Kullanım

- **Şu an çalıyor**: o an ses çıkaran uygulamalar. **Az önce**: son 10 dakikada susan uygulamalar. **Ayarlı**: ayarı değiştirilmiş diğer uygulamalar.
- Kaydırıcı sesi kısar, hoparlör düğmesi susturur, "Hepsini sustur" her şeyi susturur.
- Menü çubuğu simgesi sistem sesini 10 adımda gösterir. Bir uygulama çalarken hoparlör dolu, sistem susturulmuşken üstü çizilidir.
- Ses tuşları: uygulama seviyeleri sistem sesini iki yönde takip eder; susturma tuşu ile "Hepsini sustur" tek durumdur. Sistem sesi en yüksekteyken ses açmaya devam edince kısılmış ve susturulmuş uygulamalar da açılır.
- ⋯ menüsünde dil (English, Türkçe, 简体中文, Español, हिन्दी, العربية, Français ya da sistem dili), "Açılışta başlat" ve çıkış bulunur.
- Ayarlar uygulama kapanınca da saklanır.

## Sınırlar

- Ses uygulama başına yönetilir, tarayıcı sekmesi başına değil.
- Uygulama başına ses yalnız VolumeDeck çalışırken geçerlidir; kapatınca ses normale döner.
- Ses yalnız kısılabilir, %100'ün üstüne çıkarılamaz.
- Ayarlanan uygulama varsayılan çıkış cihazında, normalden yaklaşık 22 ms geç çalar.

## Nasıl çalışır

VolumeDeck, Core Audio üzerinden ses çıkaran süreçleri izler. Ayarlanan her uygulama için özgün çıkışı susturan bir Core Audio süreç tap'i kurar, seçilen kazancı uygular ve sonucu varsayılan çıkış cihazında çalar. %100'deki uygulamalara dokunulmaz. Ses kaydedilmez ya da saklanmaz.

## Geliştirme

```sh
swift test                                      # testler
swift run VolumeDeck --dump                     # ses süreçlerini listeler (arayüz açmaz)
open -n build/VolumeDeck.app --args --popover   # gerçek menü çubuğu penceresini açar
```

## Lisans

[MIT](LICENSE)
