# BrickForge — 3D Mobil İnşaat ve Tuğla Üretim Simülatörü

Godot 4.3 (GL Compatibility) ile yapılmış, Android için yatay ekran 3D oyun.

## Oynanış döngüsü
1. **Çamur Haznesi** → çamur al (eğilip alma animasyonu, elde çamur teknesi görünür)
2. **Ahşap Kalıp** → çamuru dök → bastırıp doldur → kalıbı kaldır → yaş tuğlalar tahtada belirir
3. **Yaş tuğlaları al** → **Kurutma Alanı**na diz (koyu/parlak → zamanla açık/mat kerpiç)
4. **Kuruyan tuğlaları topla** → şantiyedeki **TESLİM** alanına götür
5. Tuğlalar stok yığınından kalkıp plandaki **doğru koordinatlara** uçar, yapı **sıra sıra** yükselir
6. Yapı yükseldikçe **iskele** ve **vinç** kurulur; tamamlanınca ödül + yeni proje

10 farklı proje: kerpiç duvar, ev, depo, savunma duvarı, kule, tapınak, taş temelli konak,
anıt, basamaklı piramit, şehir kapısı.

## Akçe ve yetenekler
- Yapıya yerleşen **her tuğla 1 akçe** kazandırır; her tuğlanın ödül durumu (proje + plan sırası)
  kayıtta tutulur, aynı tuğla ikinci kez ödül vermez. Proje bitince ayrıca tamamlama bonusu.
- 12 yetenek, 4 kategori (Ustalık, Taşıma, Üretim, İnşaat); her seviye oyunda gerçek bir değeri değiştirir.

## Akış
Ana menü (gerçek oyun dünyası arka planda) → doğrudan oyun → 7 görevli eğitim (yerde yön oku + ustanın baloncuğu) → serbest oyun.
Oyunda yalnızca yaşlı usta karakteri vardır; taşıma otomasyonu toplayıcı + bant ile yapılır.

## Karakter ve animasyon
- Ana karakter: verilen Mixamo FBX (`assets/character/peasant.fbx`, 43 kemikli mixamorig).
- FBX'te animasyon olmadığı için tüm klipler bu iskelete kodla üretilir (`scripts/player/anim_library.gd`):
  Idle, Walk, Run, Sprint, Start/Stop Walking, Turn Left/Right, Pick Up, Carry (yürüyüş/koşu),
  Carry Idle, Put Down, Pour Mud, Fill Mold, Remove Mold, Pick Up Brick, Place Brick,
  Push Cart, Pull Cart, Cart Idle, Celebrate.
- Her anahtar karede ileri kinematik ile kalça yüksekliği hesaplanır → ayaklar zemine basar.
- In-place klipler; basan ayağın hızı ölçülür, oyun hızına eşitlenir (ayak kayması olmaz).
- `CharacterAnimationController`: tek merkezden seçim, yumuşak geçiş, aksiyon kilidi ve güvenli iptal.

## Derleme
GitHub Actions her push'ta: otomatik oyun testi (gerçek senaryo + ekran görüntüleri →
`ci-results` dalı) ve imzalı APK → **Releases › apk-son**.

## Kontroller
Sol: joystick · Sağ: kamera sürükle / iki parmakla yakınlaştır · Büyük buton: bağlama göre etkileşim ·
Bırak · Koş · Mağaza · Menü. Klavye: WASD, E, Q, Shift.
