# Liquid Glass Player 1.1

Android va iPhone uchun Flutter musiqa pleyeri. Qurilmadagi audio, navbat,
sinxron matnlar, albom muqovalari va ekvalayzer bilan ishlaydi.

## Boshqaruv

- **Home** qurilmadan topilgan qo‘shiqlarni ko‘rsatadi. Qo‘shiqni bosib
  ijroni boshlang. Pastdagi mini-pleyerni ochib, trek, matn, navbat yoki
  ekvalayzerni boshqaring.
- **YouTube** orqali qo‘shiq izlang yoki video va pleylist havolasini
  kiriting. Havoladagi vaqt, pleylist va tartib raqami saqlanadi. Hisob
  belgisi shaxsiy kutubxona, pleylistlar va yoqtirilgan videolarni ochadi.
  Kirish va ijroni YouTube ilovasi yoki brauzer boshqaradi. YouTube
  ochilganda mahalliy ijro pauzaga o‘tadi. Navbat saqlanadi.
- **Library** ichida so‘nggi qidiruvlar, olti shisha sozlamasi, Reset,
  Copy CSS, sozlamalar va albomlar mavjud. Qidiruv tarixi, navbat va
  sozlamalar joriy sessiya davomida saqlanadi.

## Musiqa fayllari

iPhone’da Files → On My iPhone → Liquid Glass papkasi va uning ichki
papkalari skanerlanadi. Boshqa papkadan tanlangan treklar ilovaning
ImportedAudio papkasiga ko‘chiriladi. Apple Music kutubxonasi o‘qilmaydi.
Ijro uchun AVAudioEngine va o‘n diapazonli AVAudioUnitEQ ishlatiladi.

Android’da media ruxsati berilganda MediaStore skanerlanadi. Add music
from device tugmasi tizim fayl tanlash oynasini ochadi. Tanlangan fayllar
uchun vaqtinchalik ruxsat ishlatiladi. Android ekvalayzeri MediaPlayer
audio sessiyasiga ulanadi. YouTube mahalliy media ruxsatisiz ham ishlaydi.

Sinxron matn yoqilganida trek nomi va ijrochi LRCLIB xizmatiga yuboriladi.
Buni Settings orqali o‘chirish yoki lokal LRC manbasini tanlash mumkin.

## Yig‘ish va test

Flutter 3.50.3 ishlatildi. Android uchun JDK 21 va Android SDK,
iOS uchun macOS va Xcode kerak. Platforma loyihalari repozitoriyga kiritilgan.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build ios --release --no-codesign
```

Android APK sinov uchun debug kaliti bilan imzolanadi. GitHub Actions’dagi
**iOS unsigned IPA** jarayoni Runner.app faylini Payload ichiga joylaydi.
iPhone’ga o‘rnatishdan avval IPA’ni imzolash kerak.

Standart build YouTube so‘rovini YouTube’ning o‘ziga uzatadi. Ilova ichida
haqiqiy qidiruv natijalarini chiqarish uchun yig‘ish buyrug‘iga
`--dart-define=YOUTUBE_API_KEY=$YOUTUBE_API_KEY` qo‘shing. Bu kalit
binar ichida bo‘ladi. Tegishli ilova va YouTube Data API uchun cheklangan
kalitdan foydalaning. Shaxsiy pleylistlar va ijro har ikkala rejimda
YouTube’da ochiladi.

## Tuzilma

- `lib/screens` va `lib/widgets` ekranlar, o‘tishlar va animatsiyalarni chizadi.
- `lib/services` qidiruv, audio, kolleksiyalar, matnlar va sozlamalarni boshqaradi.
- `android/app/src/main/kotlin` va `ios/Runner` platforma kodini saqlaydi.
  `platform/` ichidagi nusxalar bootstrap skripti uchun sinxron saqlanadi.
