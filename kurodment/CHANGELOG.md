# Değişiklikler

## 2026-12-09 (v1.0.0)

- Motor: kararlılık ve hız düzeltmeleri. NVIDIA'da siyah/gri/titreyen nesneleri önleyen koruma (`LARP_NV_USER_ZERO`, açık; çeviri değişir: precompile gerekir),
  write-combined heap sayfa tutma (`LARP_WC_KEEP`), bellek tasarrufu (`LARP_MEMORY_SAVER`), WDDM bellek öncelikleri (`LARP_RESIDENCY_PRIORITY`),
  indirect clamp, kayıt sınırları ve descriptor yarışları düzeltmeleri, kısmi root constant güncellemesi, heapfeed birleştirme, dosya yolu düzeltmeleri.
- Ses: XMA çözücünün taşıma verisi artık oyunun arabelleğine tam yazılmıyor (küçük arabellekte reddediliyor, büyük blokta taşıyordu); arabellekte yalnız 16 baytlık işaretçi var, ses geçişleri soğuk çözülmüyor.
- Bu anahtarların her biri F10 > Kurodment Test sayfasında ve ortam değişkeniyle kapatılabilir.
- Launcher: bütün anahtar satırları tek tablodan üretilir (açıklama, varsayılan, nasıl kapatılır, arama); yeni dört satır; başsız testler.
- F10 > Picture ve launcher: yükseltici modu "ultra quality" (çıkış boyutunun %77'si).
- Derleme: `kurodment\Build-Release.ps1` programın içinde derleyen makinenin hiçbir yolunu bırakmaz.
- Not: bu sürümde ölçülmüş bir FPS kazancı iddia edilmez; alınan değişiklikler kaynaklarında test edilmiş olanlardır.

## 2026-12-09 (v0.3.0)

- Launcher: "NVIDIA and display" sayfasında yeni "Picture" kartı: çözünürlük, DLSS modu (**DLAA dahil**), keskinlik, kare üretimi,
  kare üreteci, Reflex, pozlama ve doku detayı launcher'dan seçilir; seçim oyuna `LARP_*` değişkeni olarak gider ve F10'daki
  değerin üstünde kazanır ("Game default" = F10 karar verir). Launcher `settings.ini`'ye yazmaz.
- F10 > Picture > Upscaler mode: `dlaa` seçeneği (çıkış boyutunda çizim, yalnız kenar temizliği).
- "Apply recommended settings" Picture satırlarını "Game default"a döndürür.
- Motor değişmedi: bu sürümde ölçülmüş bir FPS kazancı yok (gece ayar taraması ve üç aday değişiklik ölçütü geçmedi, alınmadı).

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
