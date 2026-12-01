# DecisionFlow Öğrenci Servisi Karar Destek Sistemi

Gaziantep İslam Bilim ve Teknoloji Üniversitesi Bilgisayar Mühendisliği Karar Destek Sistemleri dersi uygulama projesidir. Öğrenci servislerinin toplama güzergahını optimize eden, yol engeli oluştuğunda alternatif rota çıkaran ve acil bir durumda TOPSIS çok kriterli karar yöntemiyle en uygun hastaneyi öneren Flutter mobil uygulaması ve Python FastAPI backend mimarisinden oluşur.

## Klasör Yapısı

- `backend/` Python FastAPI sunucusu, OSRM rota servisi, SQLite veritabanı ve TOPSIS karar motoru
- `mobile/` Flutter mobil uygulaması, harita ekranı, yoklama, acil durum ve ne olurdu analizi
- `data/` Gaziantep pilot bölgesi için okul, öğrenci durakları ve hastane koordinat veri seti
- `docs/` API sözleşmesi, test senaryoları ve ders raporu dokümanları

## Ekip Git Dal Kuralları

- `main` dalına doğrudan kod atılmaz, birleştirme sadece test sonrası yapılır.
- `feat/backend-core` Mehmet Çelik backend iskeleti ve OSRM bağlantısı
- `feat/kds-engine` Hüsne Nur Kurt TOPSIS ve rota optimizasyon algoritmaları
- `feat/mobile-map` Şerife Yasin Flutter harita, rota çizimi ve şoför ekranı
- `feat/mobile-kds-ui` Elif Yıldırım Flutter yoklama, acil durum ve senaryo ekranları
- `feat/data-and-tests` Emrah Pekmezci Gaziantep veri seti ve test senaryoları

## Backend Hızlı Başlatma

```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Sunucu açıldıktan sonra tarayıcıdan `http://127.0.0.1:8000/docs` adresine giderek tüm uç noktaları doğrudan test edebilirsiniz.
