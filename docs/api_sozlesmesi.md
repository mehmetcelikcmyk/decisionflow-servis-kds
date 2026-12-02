# DecisionFlow Servis KDS API Sözleşmesi

Bu belge Flutter mobil ekibi ile Python backend ekibinin birbirini beklemeden paralel çalışabilmesi için sabitlenen JSON istek ve yanıt formatlarını tanımlar.

Temel Sunucu Adresi `http://127.0.0.1:8000`

---

## 1. Öğrenci ve Durak Listesini Getir

`GET /api/students`

Yanıt Örneği
```json
{
  "school": {
    "name": "Gaziantep Anadolu Lisesi",
    "lat": 37.0662,
    "lng": 37.3833
  },
  "students": [
    {
      "id": 1,
      "name": "Ahmet Yılmaz",
      "stop_name": "İbrahimli 1. Bölge Durağı",
      "lat": 37.0785,
      "lng": 37.3264,
      "attending": true
    }
  ]
}
```

---

## 2. Hastane Listesini Getir

`GET /api/hospitals`

Yanıt Örneği
```json
{
  "hospitals": [
    {
      "id": 1,
      "name": "Gaziantep Şehir Hastanesi",
      "lat": 37.0185,
      "lng": 37.3924,
      "pediatric_er_score": 10,
      "trauma_score": 10,
      "occupancy_percent": 48
    }
  ]
}
```

---

## 3. Güzergah Optimizasyonu ve Dinamik Durak Atlama

`POST /api/route/optimize`

İstek Örneği
```json
{
  "bus_location": { "lat": 37.0798, "lng": 37.3190 },
  "attending_student_ids": [1, 2, 3, 5, 6, 8, 9, 10, 11, 12],
  "blocked_points": [
    { "lat": 37.0710, "lng": 37.3450, "reason": "Yol çalışması" }
  ]
}
```

Yanıt Örneği
```json
{
  "ordered_stop_ids": [1, 2, 3, 5, 6, 8, 9, 10, 11, 12],
  "skipped_student_ids": [4, 7],
  "total_distance_km": 14.8,
  "total_duration_min": 26.5,
  "saved_duration_min": 5.4,
  "saved_fuel_liters": 0.42,
  "provider": "osrm",
  "polyline": [
    [37.0798, 37.3190],
    [37.0785, 37.3264]
  ],
  "summary_text": "2 gelmeyen öğrenci duraktan çıkarıldı, 5.4 dakika ve 0.42 litre yakıt tasarrufu sağlandı."
}
```

---

## 4. Acil Durum Çok Kriterli Hastane Seçimi TOPSIS

`POST /api/emergency/hospital`

Vaka Türleri `bayilma`, `travma`, `alerji`, `yuksek_ates`

İstek Örneği
```json
{
  "bus_location": { "lat": 37.0725, "lng": 37.3480 },
  "emergency_type": "bayilma",
  "weights": {
    "duration": 0.40,
    "occupancy": 0.25,
    "pediatric_er": 0.20,
    "case_match": 0.15
  }
}
```

Yanıt Örneği
```json
{
  "recommended_hospital_id": 2,
  "rankings": [
    {
      "hospital_id": 2,
      "name": "Gaziantep Üniversitesi Tıp Fakültesi Hastanesi",
      "topsis_score": 0.864,
      "distance_km": 4.2,
      "eta_min": 7.5,
      "occupancy_percent": 52,
      "pediatric_er_score": 9,
      "reason": "Varış süresi kısa ve çocuk acil birimi uygunluğu yüksek olduğu için ilk sırada önerildi.",
      "polyline": [
        [37.0725, 37.3480],
        [37.0376, 37.3143]
      ]
    }
  ]
}
```

---

## 5. Ne Olurdu Senaryo Kıyaslama Analizi

`POST /api/route/what-if`

İstek Örneği
```json
{
  "bus_location": { "lat": 37.0798, "lng": 37.3190 },
  "attending_student_ids": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
  "traffic_multiplier": 1.35,
  "blocked_points": [
    { "lat": 37.0680, "lng": 37.3520, "reason": "Ana cadde kapalı" }
  ]
}
```

Yanıt Örneği
```json
{
  "baseline": {
    "distance_km": 17.2,
    "duration_min": 31.0,
    "estimated_fuel_liters": 2.06
  },
  "scenario": {
    "distance_km": 19.4,
    "duration_min": 41.8,
    "estimated_fuel_liters": 2.33
  },
  "delta": {
    "distance_diff_km": 2.2,
    "duration_diff_min": 10.8,
    "fuel_diff_liters": 0.27
  },
  "recommendation": "Ana cadde engeli nedeniyle gecikme 10.8 dakika artıyor, alternatif çevre yolu rotası önerilir."
}
```

---

## 6. Bildirim Geçmişi ve Kalıcı Yoklama Güncelleme

`GET /api/notifications` ve `POST /api/notifications`

Veli ve okul yönetimine giden otomatik uyarı kayıtlarını SQLite veritabanından listeler veya yeni acil durum kaydı ekler.

`PATCH /api/students/{student_id}/attendance`

İstek Örneği `{ "attending": false }` gönderildiğinde öğrencinin o günkü yoklama durumunu SQLite veritabanında kalıcı olarak günceller ve bildirim kaydı oluşturur.

`GET /api/emergency/logs`

Acil durum yönlendirme geçmişini ve verilen TOPSIS kararlarını listeler.

