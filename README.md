# IRONLINE

Takım tabanlı, taktiksel birinci şahıs nişancı oyunu. Tek başına botlarla ya da yerel ağ / Radmin VPN üzerinden arkadaşlarla oynanır.

![Oynanış](captures/08_gameplay_combat.png)

| | |
|---|---|
| **Motor** | Godot 4.7 (GL Compatibility) |
| **Dil** | GDScript, yardımcı araçlar Python |
| **Harita** | Kestrel Valley, 5 kontrol noktası |
| **Takımlar** | Vanguard ve Legion, takım başına 320 bilet |
| **Maç süresi** | 20 dakika |
| **Sınıflar** | Takım lideri, piyade, sağlıkçı, destek, nişancı, tanksavar |

## Çalıştırma

1. [Godot 4.7](https://godotengine.org/) indir.
2. `project.godot` dosyasını Godot ile aç.
3. `F5` ile başlat.

## Klasörler

- `scripts/`: oyun mantığı, botlar, araçlar ve arayüz
- `shaders/`, `scenes/`: görsel efektler ve sahneler
- `tools/`: görselleri ve sesleri üreten Python betikleri
- `captures/`: ekran görüntüleri

## Kaynaklar

- Zemin dokuları ve gökyüzü: [Poly Haven](https://polyhaven.com/) (CC0 1.0)
- Yazı tipleri: Rajdhani ve Share Tech Mono (SIL OFL, metinler `assets/fonts/` içinde)
- Sesler: `tools/generate_audio.py` ile üretildi, dış ses örneği kullanılmadı
