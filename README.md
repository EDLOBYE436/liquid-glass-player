# Liquid Glass Player

Telefondagi **barcha musiqani topib, o'zining player'ida o'ynaydigan** Flutter ilova.
Dizayn — iOS 26 / Liquid Glass uslubi: fon bo'ylab sirpanib yuruvchi rang maydoni ustida
yupqa shisha panellar (blur + yorug'lik qirrasi + yaltiroq `sheen`), dumaloq "squircle"
shakllar va pastda suzuvchi mini-player + tab bar.

Platformalar: **Android** va **iOS**. Uchinchi tomon plugin yo'q — barcha native
imkoniyatlar bitta platform channel (`com.worldis391/liquidmusic`) orqali yozilgan.

## Ekranlar

| Ekran | Nima qiladi |
| --- | --- |
| **Library** (yangi home) | YouTube ulanish kartasi, "Recently played", "Liked songs", YouTube pleylistlari, albomlar lentasi, qidiruv. |
| **Songs / Albums / Artists** | Skanerlangan kutubxona, saralash, albom va ijrochi sahifalari. |
| **Now Playing** | Katta muqova, like, progress, transport, pastda 3 ta tugma: **Lyrics**, **Equalizer**, **Queue**; "···" menyu (like, play next, queue, albumga o'tish). |
| **Queue** | Hozir o'ynayotgan trek alohida, "Played" tarixi, "Up next" ro'yxati — uzun bosib sudrab tartiblash, uzoq bosib "Play this next" / "Remove". Pastda suzuvchi shuffle / play / repeat paneli. |
| **Lyrics** | LRCLIB'dan sinxron lirika, joriy qator yorqin va avtomatik markazga suriladi, qatorga bosib seek, tarjima qatorlari, pastda seek slider. Lirika topilmasa — **"No lyrics found"** kartasi va izoh. |
| **Equalizer** | Jonli spektr, presetlar (Flat, Bass Boost, Vocal, Electronic, Acoustic, Loudness, Custom), bandlar, chiqish volyumi. |
| **Settings** | Lyrics (auto-fetch, manba, tarjima), Playback (crossfade, equalizer), Accounts (YouTube), Appearance (album rangli fon, glass intensity), About. |
| **Connect YouTube / YouTube** | Demo OAuth oqimi, kanal kartasi, pleylist tanlash, import, disconnect. |

### Fon rangi musiqa muqovasiga qarab o'zgaradi

`PaletteService` muqova faylini 24 px qilib decode qilib, undagi dominant rangni (HSV hue)
hisoblaydi va 3 ta rangdan iborat palitra yasaydi. `AuraBackground` shu palitrani
`LiquidBackground` aurorasiga beradi — fon gradienti qo'shiq o'zgarganda muqova rangiga
o'tadi va sekin harakatlanadi. Settings → "Album colour background" bilan o'chirib yoqish
mumkin (o'chirilganda standart iliq aurora). Har bir albom uchun natija cache'lanadi.

### Lirika

- Manba: **LRCLIB** (`/api/get`, topilmasa `/api/search`), so'rov 10 s timeout bilan.
- `[mm:ss.xx]` teglar, bitta qatorga bir nechta teg, bir xil vaqtli ikki qator (original +
  tarjima) qo'llab-quvvatlanadi.
- **Auto-fetch** yoqilganda trek yuklanishi bilan lirika fonda yuklanadi — Lyrics ekrani
  ochilganda so'zlar tayyor turadi.
- "Local .lrc files" manbasi faqat `file://` URI bilan kelgan treklar uchun ishlaydi
  (Android MediaStore `content://` beradi, shuning uchun u yerda LRCLIB ishlatiladi).
- Lirika yo'q bo'lsa: "No lyrics found" + sabab + "Search again" / "Use LRCLIB" tugmasi.

### Equalizer va volum

- Android: `android.media.audiofx.Equalizer` MediaPlayer'ning audio session'iga ulanadi.
  Bandlar soni va chastotalari qurilma qaytargan qiymatlardan olinadi (`eqInfo`), presetlar
  standart 5 nuqtali egri chiziq bo'yicha log-chastota interpolyatsiyasi bilan quriladi.
- iOS: AVPlayer'da equalizer yo'q — ekran buni ochiq aytadi ("No system equalizer here"),
  volum esa ishlaydi.
- Volum `setVolume` orqali native pleerga uzatiladi; crossfade shu volumni trek oxirida
  0 ga, keyingi trek boshida yana ko'taradi (bitta pleer bo'lgani uchun bu dip-to-silence
  crossfade, overlapping emas).

### YouTube ulanish

Bu buildda oqim **demo rejimda** ishlaydi: `AccountsService.signIn()` Google'ga hech qanday
so'rov yubormaydi, pleylistlar ro'yxati — Namuna ma'lumot. Sabab: loyihada OAuth client id
yo'q va YouTube audio DRM bilan himoyalangan, uni lokal fayl pleeri o'ynay olmaydi. Ekranlar,
tanlash, import va Settings qatorlari haqiqiy; faqat backend stub. `AccountsService` ichidagi
`signIn` va pleylistlar ro'yxatini `google_sign_in` + YouTube Data API bilan almashtirish
kifoya. Import qilingan pleylistlar Library'da "From YouTube" bo'limida ko'rinadi va bosilganda
manbasini tushuntiruvchi sheet ochiladi.

## Tuzilma

```
lib/
  main.dart / app.dart        ilova ildizi, servislar (AppScope orqali), prefetch
  app_scope.dart              InheritedWidget: barcha servislar
  theme/palette.dart          rang, matn, theme
  models/                     Track, Album, ArtistGroup
  services/
    bridge.dart               platform channel + PlaybackBridge (volume, eq ham)
    music_library.dart        ruxsat, skan, guruhlash
    player_service.dart       navbat, transport, 280 ms poll, crossfade, tahrirlash
    settings_service.dart     lirika / playback / appearance sozlamalari
    collections_service.dart  liked, recent tarix
    lyrics_service.dart       LRCLIB + LRC parser + cache
    palette_service.dart      muqovadan dominant rang
    accounts_service.dart     YouTube (demo OAuth + pleylistlar)
    audio_effects.dart        ekvalayzer holati, presetlar
  widgets/
    glass.dart                GlassPanel / GlassIconButton / LiquidSlider / GlassChip / GlassScope
    liquid_background.dart    harakatlanuvchi aurora (accents bilan) + vignette
    aura_background.dart      album palitrasini tanlaydigan fon
    page_scaffold.dart        GlassPage, GlassPageHeader, showGlassSheet, glassRoute
    controls.dart             GlassSwitch, SectionLabel, SettingsGroup, SettingRow, EqBandSlider, SpectrumBars
    art_image.dart            muqova + gradient fallback
    track_tile.dart           qator + 3 tayoqchali ekvalayzer
    mini_player.dart, glass_nav_bar.dart, common.dart
  screens/                    home_shell, library, songs/albums/artists, track_list, now_playing,
                              queue, lyrics, equalizer, settings, connect_youtube, youtube_connected

platform/
  android/.../MainActivity.kt  MediaStore skan + MediaPlayer + Equalizer + ruxsatlar
  android/.../AndroidManifest.xml
  ios/Runner/AppDelegate.swift MPMediaQuery + AVPlayer + volum (bitta fayl, pbxproj tegmasdan)
  ios/Runner/Info.plist        NSAppleMusicUsageDescription, background audio
```

## Ishga tushirish

Loyihada faqat matn fayllari bor: Gradle wrapper (`gradle-wrapper.jar`) va
`Runner.xcodeproj` — binar/qo'lda yozib bo'lmaydigan fayllar. Shuning uchun bir marta
bootstrap kerak:

```powershell
# Flutter 3.22+ PATH da bo'lishi kerak
powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1
```

Skript `flutter create --platforms=android,ios --org com.worldis391 --project-name liquid_glass_player .`
ni ishga tushiradi (skafoldni yaratadi), so'ng `platform/` ichidagi haqiqiy native
fayllarni ustiga ko'chiradi va `flutter pub get` qiladi.

Keyin:

```powershell
flutter devices
flutter run                 # ulangan telefonda
flutter build apk --release # Android APK -> build\app\outputs\flutter-apk\app-release.apk
```

Yoki tayyor skript (SDK/JDK yo'llarini o'zi qo'yadi):

```powershell
powershell -ExecutionPolicy Bypass -File .\build_apk.ps1
powershell -ExecutionPolicy Bypass -File .\build_apk.ps1 -Split   # ABI bo'yicha kichik APK'lar
```

APK debug kalitlari bilan imzolangan (`android/app/build.gradle.kts` → `signingConfigs.debug`),
shuning uchun test uchun telefonga to'g'ridan-to'g'ri o'rnatiladi. Play Store uchun o'z
keystoringiz bilan almashtiring.

iOS:

```bash
cd ios && pod install --repo-update   # plugin yo'q, lekin Flutter pod'ni baribir talab qiladi
flutter run -d <iphone-id>            # macOS + Xcode 15+ shart
flutter build ipa --release           # App Store / TestFlight uchun
```

yoki `bash build_ios.sh` (macOS'da, `ios/` papkasi bootstrap'dan keyin mavjud bo'lsa).

**iOS build faqat macOS'da (Xcode bilan) yig'iladi** — Windows'da Apple toolchain yo'q, shuning
uchun bu muhitda iOS binar chiqarilmadi. iOS loyihasi (`ios/`) to'liq tayyor: `AppDelegate.swift`
`setVolume` / `eqInfo` / `setEq` metodlarini qo'llab-quvvatlaydi, `Info.plist` da musiqa
kutubxonasi ruxsati va background audio bor. iPhone'ga o'rnatish uchun Mac'da Xcode'da
`Runner` target → Signing & Capabilities → Team tanlang, keyin `flutter run -d <iphone>`.

Mac bo'lmasa: repoda `.github/workflows/ios-unsigned.yml` bor — GitHub Actions'da qo'lda
ishga tushiring, `Runner-unsigned.ipa` artifact'ini yuklab oling, Windows'da **Sideloadly**
yoki **AltStore** bilan Apple ID orqali imzolab iPhone'ga o'rnating (7 kunlik free-signing
cheklovi bilan).

Simulyatorda musiqa kutubxonasi bo'sh — **haqiqiy iPhone**da sinang.

## Ruxsatlar

| Platforma | Ruxsat | Izoh |
| --- | --- | --- |
| Android 13+ | `READ_MEDIA_AUDIO` | MediaStore orqali audio |
| Android ≤12 | `READ_EXTERNAL_STORAGE` | shu maqsadda |
| Android | `INTERNET` | LRCLIB'dan lirika |
| iOS | `NSAppleMusicUsageDescription` | `MPMediaLibrary` ruxsati |
| iOS | `UIBackgroundModes: audio` | ekran o'chganda / silent switch'da ham ovoz |

Ruxsat berilmasa ilova shisha kartada tushuntiradi va "Open settings" tugmasini beradi.

## Cheklovlar (aniq, yashirmayman)

1. **Apple Music obuna treklari o'ynalmaydi** — ular DRM bilan himoyalangan va qurilmada
   audio asset yo'q. `isCloudItem` va `assetURL == nil` bo'lgan elementlar skan paytida
   tashlab yuboriladi. Qurilmada sinxronlangan / sotib olingan / Files orqali qo'yilgan
   audio o'ynaydi.
2. **iOS build Windows'da bajarilmagan** — macOS Xcode talab qiladi. iOS loyihasi va native
   kod yozilgan, lekin iOS kompilyatsiyasi shu muhitda tekshirilmagan.
3. **YouTube — demo** (yuqorida batafsil). YouTube audio DRM tufayli lokal pleerda o'ynalmaydi.
4. **Normalize volume yo'q** — Settings'da o'chirilgan ("Not in this build") qilib qo'yilgan;
   haqiqiy normalizatsiya uchun loudness tahlili kerak.
5. **Sozlamalar, liked, tarix va navbat sessiya ichida yashaydi** — `shared_preferences`
   kabi pluginlar ataylab qo'shilmagan.
6. **Fon xizmati (Android foreground service) yo'q** — ekran o'chganda o'ynaydi
   (`WAKE_LOCK`), lekin OS jarayonni o'ldirsa to'xtaydi.
7. Lock screen / notification boshqaruvi yo'q (`MPNowPlayingInfoCenter` va Android
   MediaSession qo'shilmagan).

## Dizayn qarorlari

- `BackdropFilter` faqat **chrome**da: mini-player, tab bar, tugmalar, sahifa sarlavhalari,
  sheet. Ro'yxat qatorlari — shishasiz yarim shaffof kartalar. Sabab: har bir blur
  harakatlanuvchi fon ustida qayta hisoblanadi; 2000 qatorli ro'yxatda bu FPS ni o'ldiradi.
- Fon 14 Hz da (`Timer.periodic(70ms)` + `ValueNotifier`) yangilanadi — to'liq 60/120 Hz
  ticker shart emas, ko'z farqi yo'q, quvvat tejaydi.
- Glass intensity — `GlassScope` InheritedWidget orqali: `GlassPanel` tint/blur/edge
  qiymatlarini shu koeffitsiyentga ko'paytiradi, sozlama slayderi butun UI'ga darhol ta'sir
  qiladi.
- Native holat **poll** qilinadi (280 ms), event channel emas: ikki platformada bir xil
  kichik kod, `completed` flagi Dart tomonidan avtomatik keyingi trekka o'tadi.
- Muqovalar `cacheDir/albumart/<albumId>.jpg` ga bir marta yoziladi va `cacheWidth` bilan
  decode qilinadi — xotira va skan tezligi uchun.
- Navbatdagi qatorlar `queueKeys` (barqaror int ID) bilan kalitlanadi — bitta trek ikki
  marta navbatga qo'yilsa ham `ReorderableListView` buzilmaydi.
