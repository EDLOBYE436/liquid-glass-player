# Liquid Glass Player 1.5

Android va iPhone uchun Flutter musiqa pleyeri. Qurilmadagi audio, navbat,
sinxron matnlar, albom muqovalari va ekvalayzer bilan ishlaydi.

## Boshqaruv

- **Home** qurilmadan topilgan qo‘shiqlarni ko‘rsatadi. Qo‘shiqni bosib
  ijroni boshlang. Pastdagi mini-pleyerni ochib, trek, matn, navbat yoki
  ekvalayzerni boshqaring.
- **YouTube** bo‘limida iPhone’da Sign in with Google va Create Google
  account tugmalari rasmiy sahifalarni ilova ichidagi Safari oynasida ochadi.
  Bu hisob YouTube saytida ishlaydi. Liquid Glass parolni yoki Google
  profilini o‘qimaydi.
- **Paste & play** nusxalangan video yoki pleylistni ochadi. Havoladagi
  pleylist, tartib raqami va vaqt saqlanadi. Ochiq videolar uchun YouTube
  IFrame pleyeri ishlatiladi. Maxfiy yoki joylashtirish cheklangan videolar
  uchun YouTube site tugmasini tanlang. Ijro boshlanishi uchun ba’zan
  videodagi Play tugmasini bosish kerak. Pleylist Home ro‘yxatida ko‘rinadi.
  Ilova YouTube IFrame API orqali ochiq pleylistdagi treklarni olib,
  ularni Home navbatiga joylaydi. Video oynasi yopilganda ijro to‘xtaydi.
- **Library** ichida so‘nggi qidiruvlar, olti shisha sozlamasi, Reset,
  Copy CSS, sozlamalar va albomlar mavjud. Qidiruv tarixi, navbat va
  sozlamalar joriy sessiya davomida saqlanadi.

## YouTube pleylistini saqlash

1. YouTube yoki YouTube Music ichida Share → Copy link tugmasini bosing.
2. Liquid Glass ichida Library → YouTube playlists → Paste & add tugmasini bosing.
   Havolani YouTube qidiruviga kiritib, Save playlist ni ham tanlash mumkin.
3. Pleylist nomini bosib ijroni boshlang. Trekni tanlash uchun pleyer ostidagi
   ro‘yxatdan foydalaning. Previous va Next tugmalari navbatni boshqaradi.

Pleylist havolasidagi `list` identifikatori saqlanadi. Shu pleylistdagi boshqa
video havolasi yangi nusxa yaratmaydi. Saqlangan pleylist boshidan ijro etiladi.
Yakka video havolalari Saved videos ro‘yxatiga qo‘shiladi. Play all barcha
saqlangan videolarni qo‘shilgan tartibda ijro etadi. Uch nuqtali menyudan
nomni o‘zgartirish, YouTube’da ochish yoki ro‘yxatdan olib tashlash mumkin.

Havolalar va nomlar telefonda saqlanadi. Ijro uchun internet kerak.
YouTube ruxsat bergan treklargina ilova ichida ijro etiladi. Maxfiy
pleylist uchun Open on YouTube orqali hisobingizga kiring.

## Ekran qulflanganda tinglash

iPhone’da mahalliy fayllar uchun navbat, avtomatik keyingi trek, takrorlash,
aralashtirish va qulf ekranidagi boshqaruv tugmalari iOS audio sessiyasida ishlaydi.

1. Library → YouTube playlists → Screen off ni yoqing.
2. Pleylistni bosing. Home qo‘shiqlarini kerakli tartibda belgilang yoki
   Add music from device orqali o‘zingizdagi fayllarni tanlang.
3. Save ni bosing. Bu tartib pleylistga bog‘lanadi va ijro boshlanadi.
   Ro‘yxatni o‘zgartirish uchun uch nuqta → Link songs from Home ni tanlang.
4. Onlayn videolarga qaytish uchun Screen off ni o‘chiring.

YouTube havolasi o‘zi mahalliy audio fayl yaratmaydi. Video ko‘rinmay
qolganda YouTube oqimi to‘xtaydi. Videolar yuklab olinmaydi.
[YouTube IFrame qoidalari](https://developers.google.com/youtube/terms/developer-policies).

## Musiqa fayllari

iPhone’da Files → On My iPhone → Liquid Glass papkasi va uning ichki
papkalari skanerlanadi. Boshqa papkadan tanlangan treklar ilovaning
ImportedAudio papkasiga ko‘chiriladi. Pleyer to‘xtagan bo‘lsa, tanlangan
fayllar darhol navbat bilan ijro etiladi. Musiqa allaqachon chalayotgan
bo‘lsa, yangi qo‘shiqni boshlash uchun Play now tugmasini bosing.
Apple Music kutubxonasi o‘qilmaydi.
Odatda AVAudioPlayer ishlatiladi. EQ yoqilganida va diapazonlar
o‘zgartirilganda AVAudioEngine va o‘n diapazonli AVAudioUnitEQ ishlaydi.
Ijro xatosi va qayta urinish tugmasi ilovada ko‘rinadi.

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
kalitdan foydalaning. Shaxsiy pleylistlar YouTube saytida ochiladi.

## Tuzilma

- `lib/screens` va `lib/widgets` ekranlar, o‘tishlar va animatsiyalarni chizadi.
- `lib/services` qidiruv, audio, kolleksiyalar, matnlar va sozlamalarni boshqaradi.
- `android/app/src/main/kotlin` va `ios/Runner` platforma kodini saqlaydi.
  `platform/` ichidagi nusxalar bootstrap skripti uchun sinxron saqlanadi.
