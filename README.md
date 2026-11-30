# Pharmacy Manager (Offline Flutter)

ဆေးဆိုင်ပိုင်ရှင်တစ်ဦးတည်း စီမံခန့်ခွဲရန် offline-first Flutter app ဖြစ်သည်။ Local SQLite database သုံးပြီး internet မလိုဘဲ အလုပ်လုပ်ပါသည်။

## MVP
- ဆေးစာရင်း: အမည်၊ category၊ unit၊ batch၊ expiry၊ ဝယ်/ရောင်းဈေး၊ stock၊ minimum stock
- Stock ဝင်/အရောင်း stock ထွက် မှတ်တမ်းနှင့် low-stock dashboard
- အရောင်းမှတ်တမ်း၊ ဝင်ငွေ၊ အသုံးစရိတ်၊ လက်ကျန်ငွေ
- CSV backup/share

## Build
Local: `flutter pub get && flutter run`
Android APK: GitHub Actions workflow က release APK ကို build လုပ်ပြီး Actions artifact အဖြစ် ထုတ်ပေးပါသည်။
