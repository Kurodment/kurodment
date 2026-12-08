# Kurodment

Xbox Series (GDK) başlıklarını PC'de D3D12 çeviri katmanı üzerinden çalıştıran bir uyumluluk katmanı / runtime.
Kurodment **yalnızca FPS, optimizasyon ve bunları destekleyen kararlılık** içindir (kamera, FOV, birinci şahıs,
giriş/QoL gibi şeyler bu projeye girmez). Oyun dosyaları pakete dahil değildir; kendi kopyan gerekir.
GPL-3.0-or-later; telif sahipleri `NOTICE` dosyasında, üçüncü taraf lisansları `licenses\` klasöründe.

Gereken: Windows 10/11 x64, NVIDIA kart (RTX), donanım hızlandırmalı GPU zamanlaması açık (kare üretimi için).

## İlk açılış (sırayla)

1. **`Kurodment.cmd`** ile launcher'ı aç.
2. **01 // LAUNCH CORE**'da oyun klasörünü kontrol et (launcher'da seçtiğin klasör).
3. **02 // NVIDIA & DISPLAY → SET SHADER HEAP (ADMIN)**: bir kez, yönetici izni ister (`Kurodment.exe` NVIDIA sürücü
   profiline girer; yoksa ışın izleme çökebilir).
4. **PRECOMPILE PIPELINES** (oyun klasörüyle, ayrı pencerede): `cache\` boş başladığı için shader'ları ve pipeline'ları
   sıfırdan üretir. **İlk seferde uzun sürer** (dakikalar, belki daha fazla; 12 iş parçacığının hepsi çalışır). Bitince
   pencereyi kapat.
5. **LAUNCH GAME**.

Sonraki açılışlarda 5 yeterli (Auto precompile yalnızca bir şey değiştiyse çalışır). Yeni bir Kurodment.exe geldiğinde ya da
"Tiled shadow form" değiştiğinde 4'ü yinele.

## Oyun içinde

- **F9**: FPS ve performans paneli. **F10**: ayar menüsü. Sayfa değiştirme: Page Up/Down ya da Tab (kolda LB/RB).
- **F10 → "Kurodment Test"**: yedi deneme anahtarı; canlı aç/kapat, F9'daki FPS'e bak. Hangisi ne işe yarar, neye
  bakmalı: **`TEST-LISTESI.md`**.
- Upscaler, DLSS, kare üretimi, Reflex, frame cap: F10 → Picture (launcher bunlara dokunmaz).

## Klasörler

| | |
|---|---|
| `Kurodment.cmd`, `bin\Kurodment.ps1` | launcher |
| `bin\` | `Kurodment.exe`, DLL'ler (`D3D12\`, `dlss\`, `streamline\`, `fsr\`), `shader-replace\`, araç betikleri |
| `data\7952987A\` | **save'in** (`saves\`, `storage\`, `settings.ini`); silinmez |
| `cache\` | çevrilmiş shader'lar, pipeline'lar (precompile üretir); silinirse yeniden üretilir |
| `logs\` | `play.log` (her açılışta yenilenir), raporlar |
| `bindings.ini`, `Kurodment.ini` | tuş atamaları, launcher ayarları |
| `src\`, `src-work\` | kaynak (git); `src-work\` `kurodment-main` dalının çalışma kopyası |
| `_kaynaklar\`, `_KORUNAN\` | fork kaynakları, yedekler (silmeden önce sor) |

## Belgeler

`TEST-LISTESI.md` (denenecek anahtarlar) · `LAUNCHER-MAP.md` (her launcher ayarı ve değişkeni) · `FEATURES.md`
(fork envanteri ve kararlar) · `CHANGELOG.md` · `BUILD.txt` (sürümler, hash'ler, DLL'lerin kaynağı) · `CLAUDE.md`
(Claude Code oturumları için) · `licenses\`.

## Sorun olursa

`logs\play.log` ve **05 // TOOLS → ZIP LOGS FOR REPORT** (Windows kullanıcı adı ve PC adı çıkarılır). Çökme dökümü için
F10 yerine ortam değişkeni: `LARP_CRASH_DUMP=small` (05 // TOOLS → Extra switches).
