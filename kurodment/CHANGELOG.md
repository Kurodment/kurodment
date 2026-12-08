# Değişiklikler

## 2026-12-08 (ikinci tur)

- Alınan düzeltmeler: kararlılık (display'siz adaptörde blob'lar kalıcı, RT index buffer boyutu, replay TLS, fence referansı,
  offset taşması, eşzamanlı cache dosyası), kare üretiminde kamera hareketinin hareket vektörlerine bırakılması.
- `LARP_LIST_KEEP_KB` (varsayılan 64): komut listesi konteynerlerinin tuttuğu kapasite; uzun oturumda bellek büyümesini sınırlar.
- `LARP_CHILD_GUARD` (varsayılan açık): silinmiş çocuk varlığı çağırmak yerine atlar; yalnız desteklenen yapıda, bayt kontrollü.
- Varsayılanlar kaynak projelerin yayınladığı değere çekildi: `INDIRECT_WAIT`, `EVEN_PACING`, `SL_NEUTRAL_CAMERA` açık.
- F10 "Kurodment Test" sayfası artık bir acil kapatma listesi: her satır varsayılanını ve kapatma yolunu söyler.
- Bench kısaldı (en fazla yaklaşık 4 dk): dünyaya girince 10 sn ısınma, 90 sn ölçüm; `logsps-history.csv`'ye ortalama, %5 düşük ve
  en uzun takılma yazılır.
- Düzeltme: `precompile` temiz kurulumda `cache\pipelines` yokken `precompiled.txt` yazamıyordu; launcher'ın bitiş mesajı
  program çıktısını çıkış kodu sanıyordu.
- Çeviri anahtarı: kaynak dosyalarının metni anahtara girer; çeviriciye dokunan her değişiklik yeniden PRECOMPILE gerektirir.

## İlk derleme (2026-12-08)

- Temiz kurulum: `cache\` boş başlar; ilk açılış sırası SET SHADER HEAP (ADMIN) → PRECOMPILE PIPELINES → LAUNCH GAME.
- F10 "Kurodment Test" sayfası (canlı ve yeniden başlatınca satırlar), launcher, `LARP_*` anahtarları.
