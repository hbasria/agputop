# 🖥️ agputop

Terminal tabanlı, gerçek zamanlı Apple Silicon GPU izleme aracı. M1/M2/M3 Mac'ler için tasarlanmıştır.

## Özellikler

- **GPU Utilization** — büyük % göstergesi + renkli bar
- **Sparkline grafikler** — 60 saniyelik GPU kullanım ve güç geçmişi
- **Power breakdown** — CPU / GPU / ANE güç tüketimi
- **Thermal pressure** — Nominal / Moderate / Heavy / Critical
- **GPU frekansı** (MHz)
- Otomatik renk kodlama (yeşil → sarı → turuncu → kırmızı)
- `sudo` olmadan **simülasyon modu** ile çalışır

## Kurulum

### Gereksinimler
- macOS 13+ (Ventura veya üzeri)
- Xcode Command Line Tools
- Apple Silicon Mac (M1/M2/M3)

### Build

```bash
chmod +x build.sh
./build.sh
```

### Çalıştırma

```bash
# Gerçek metrikler (önerilen)
sudo .build/release/agputop

# Demo modu (sudo gerektirmez)
.build/release/agputop

# Sistem geneline kur
sudo cp .build/release/agputop /usr/local/bin/
sudo agputop
```

## Çalışma Prensibi

| Katman | Teknoloji |
|--------|-----------|
| GPU Metrikleri | `powermetrics` (Apple private API) |
| Thermal | IOKit thermal pressure |
| UI | Native ANSI escape codes |
| Güncelleme | 1 saniye interval |

`powermetrics` komutu Apple'ın kendi araçlarından biri olup M-series GPU'ların
gerçek active residency, frekans ve güç verilerini verir.

## Kontroller

| Tuş | Eylem |
|-----|-------|
| `q` | Çıkış |
| `Ctrl+C` | Çıkış |

## Ekran Görüntüsü

```
  agputop - Apple Silicon GPU Monitor  M3 / Unified Memory Architecture
────────────────────────────────────────────────────────────────────────────

  GPU ACTIVE

   42.7%
  [ ██████████████████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░ ]  847 MHz

  GPU Power: 3.42 W   CPU Power: 5.21 W   ANE Power: 0.20 W   ...

  GPU Utilization (60s)   Peak: 78.3%  Avg: 41.2%
  100% ··············································████···
       ·········································█████████···
       ···································██████████████···
   50% ·····················█████████████████████████████··
       ·················████████████████████████████████···
       ············██████████████████████████████████████··
    0% ········████████████████████████████████████████████
       ────────────────────────────────────────────────────
```
