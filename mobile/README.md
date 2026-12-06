# GüvenServis — DecisionFlow Mobil Arayüz (`feat/mobile-kds-ui`)

Bu klasör, **GİBTÜ Karar Destek Sistemleri (Grup 5 • DecisionFlow)** projesi kapsamında geliştirilen Flutter mobil arayüzünü içerir. Uygulama hem **Şoför** hem de **Veli / Öğrenci** rollerine özel iki taraflı arayüz sunar.

---

## Uygulama Ekranları ve Akış Özeti

### 1. İki Taraflı Kapalı Sistem Giriş Ekranı (`lib/screens/login_screen.dart`)
- **Şoför Girişi:** Kayıtlı servis plakası (`27 S 1042`) ve şifre (`1234`) ile Şoför Paneline girer.
- **Veli / Öğrenci Girişi:** Güvenlik gereği herkese açık serbest "Kayıt Ol" bulunmaz. Yalnızca okul servis listesinde kayıtlı öğrenciler (`1001`–`1012`) giriş yapabilir veya **İlk Giriş Doğrula** sekmesinden öğrenci numarası + kayıtlı veli telefonu ile hesabını doğrulayabilir. Kayıtsız numaralar (ör. `9999`) engellenir.
- **Hızlı Demo Girişi:** Test ve sunum kolaylığı için en altta `Şoför Demo` ve `Veli Demo` kısayolları bulunur.

---

### 2. Şoför Paneli (`lib/screens/home_shell.dart`) — 4 Sekme
1. **Harita (`lib/screens/map_integration_screen.dart`):**
   - Üstte sabit **Tek Tuş Acil Durum** çubuğu, tam boy geniş harita alanı ve altta sade şoför özet bandı (`Öğrenci sayısı`, `Mesafe`, `Tahmini varış`).
   - Senaryo ekranından **"Haritada Göster"** denildiğinde kesikli gri Eski Rota ile canlı Yeni Alternatif Rotayı doğrudan harita üzerinde önizler.
   - Şerife'nin `feat/mobile-map` dalındaki OpenStreetMap katmanı `HomeShell(mapScreenBuilder: ...)` yuvasına doğrudan bağlanabilir.
2. **Yoklama (`lib/screens/attendance_screen.dart`):**
   - Üstte tek satırlık **Tarihe Dayalı Takvim Şeridi** (`Bugün`, `Yarın`, sonraki günler + takvim seçici) ve o güne özel **Dinamik Durak Atlama Tasarruf Bandı**.
   - Her öğrenci için tek dokunuşla **Geliyor / Gelmeyecek** anahtarı, bugün için **`Bindi ✓`** işareti ve sağlık notu olan öğrencilerde dokunulabilir kırmızı **Sağlık/Alerji ikonu**.
3. **Senaryo Analizi (`lib/screens/what_if_screen.dart`):**
   - 2 adımlı sade ve animasyonlu akış:
     - **1. Adım:** Sadece durum seçimi (`Ana Cadde Kapalı`, `Yoğun Sabah Trafiği`, `Özel Öncelik` + açılır 3 ağırlık çubuğu) ve **`Analizi Başlat`** butonu.
     - **2. Adım:** Kısa hesaplama animasyonu sonrası mini görsel rota karşılaştırması (kesikli gri Eski vs canlı Yeni), 3 büyük özet kutusu (`Süre`, `Mesafe`, `Maliyet`), tek cümle öneri ve **`Haritada Göster`** butonu.
4. **Bildirimler (`lib/screens/notifications_screen.dart`):**
   - Acil durum, durak atlama ve rota değişimlerinde otomatik oluşan saat damgalı bildirim geçmişi ve kategori filtreleri.
5. **Tek Tuş Acil Durum (`lib/screens/emergency_screen.dart`):**
   - Her sekmenin sağ üstündeki **`ACİL`** butonundan veya harita üst çubuğundan açılır.
   - Sağ üstte **`112`** arama kısayolu, üstte isteğe bağlı **Öğrenci Seçimi** (seçilen öğrencinin kan grubu, alerji ve ilaç notu anında görünür; alerjisi varsa otomatik *Alerjik Reaksiyon* seçilir) ve 4 büyük vaka butonu (`Bayılma`, `Travma`, `Alerjik Reaksiyon`, `Yüksek Ateş`) ile TOPSIS puanlı ilk 3 hastane önerisi sunulur.

---

### 3. Veli / Öğrenci Paneli (`lib/screens/parent_home_shell.dart`) — 3 Sekme
1. **Servis Takip:** Canlı servis konumu, tahmini durağa varış süresi, 3 adımlı yolculuk çubuğu (`Yola Çıktı → Servise Bindi → Okula Ulaştı`) ve **Tarihe Dayalı Servis Kullanım Takvimi** (istediği günü seçip **Geliyor / Gelmeyecek** ve **Sadece Sabah / Tüm Gün** işaretleme).
2. **Bildirimlerim:** Yalnızca veliyi ilgilendiren otomatik servis, biniş ve acil durum uyarıları.
3. **İletişim & Bilgiler:** Düzenlenebilir **Sağlık & Alerji Kartı**, **Okul Yönetimi Ataması** rozetli şoför iletişim kartı (`Ara / Mesaj`), okul yönetimi telefonu ve çıkış/hesap değiştirme.

---

## Entegrasyon Notları (Mehmet & Şerife)
- **Sunucu Bağlantısı:** Şoför panelinde sağ üstteki `⋮` menüsünden **Sunucu Bağlantı Ayarı** açılarak `http://127.0.0.1:8000` FastAPI sunucusuna geçiş yapılabilir (`lib/services/kds_api_service.dart`).
- **Ortak Tema (`lib/theme/app_theme.dart`):** Normal Rota `#1565C0`, Acil Rota `#D32F2F`, Tasarruf `#1B8A5A`, Uyarı `#E65100`, Eski Rota `#94A3B8`.
