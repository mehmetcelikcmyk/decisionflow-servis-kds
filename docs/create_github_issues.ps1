# DecisionFlow Servis KDS GitHub Repo ve Issue Kurulum Betigi
# Kullanim: Once terminalde "gh auth login" ile giris yapin, sonra bu betigi calistirin.

$RepoName = "decisionflow-servis-kds"

Write-Host "1. GitHub reposu olusturuluyor ve yerel kod yukleniyor..."
gh repo create $RepoName --public --source="." --remote=origin --push

Write-Host "2. Etiketler olusturuluyor..."
gh label create "backend" --color "0E8A16" --description "Python FastAPI ve OSRM servisleri" --force
gh label create "kds-algoritma" --color "5319E7" --description "TOPSIS ve rota optimizasyonu" --force
gh label create "flutter-harita" --color "1D76DB" --description "Flutter harita ve surucu ekrani" --force
gh label create "flutter-ui" --color "006B75" --description "Yoklama, acil durum ve ne olurdu ekranlari" --force
gh label create "veri-ve-test" --color "D93F0B" --description "Gaziantep veri seti, senaryolar ve rapor" --force

Write-Host "3. Ekip Issue kartlari aciliyor..."

gh issue create --title "[Mehmet] Gun 1-2 API Sozlesmesi, FastAPI Iskeleti ve OSRM Baglantisi" --label "backend" --body "Sorumlu Mehmet Celik. GitHub yapisi, sabit ornek JSON yanitlari, FastAPI sunucusu ve OSRM servis soyutlamasi tamamlanacak. Teslim Gun 2 aksam."

gh issue create --title "[Mehmet] Gun 5-6 Tum Modullerin Birlestirilmesi ve Canli Demo" --label "backend" --body "Sorumlu Mehmet Celik. Flutter ve FastAPI dallarinin birlestirilmesi, cakismalarin cozulmesi ve telefonda uctan uca test. Teslim Gun 5-6."

gh issue create --title "[Husne Nur] Gun 1-2 TOPSIS Cok Kriterli Hastane Secim Motoru" --label "kds-algoritma" --body "Sorumlu Husne Nur Kurt. Varis suresi, yogunluk, cocuk acil ve vaka uyumu kriterleriyle TOPSIS algoritmasi ve karar gerekcesi metni. Teslim Gun 2 aksam."

gh issue create --title "[Husne Nur] Gun 3-4 Rota Optimizasyonu, Durak Atlama ve Ne Olurdu Motoru" --label "kds-algoritma" --body "Sorumlu Husne Nur Kurt. Durak siralama, gelmeyen ogrenci tasarruf hesabi ve yol kapanmasi senaryo kiyaslama fonksiyonlari. Teslim Gun 4."

gh issue create --title "[Serife] Gun 1-2 Flutter OpenStreetMap Harita ve Durak Pinleri" --label "flutter-harita" --body "Sorumlu Serife Yasin. flutter_map kurulumu, Gaziantep haritasi, servis, durak, okul ve hastane ikonlari. Teslim Gun 2 aksam."

gh issue create --title "[Serife] Gun 3-4 Rota Cizimi, Sofor Bilgi Karti ve Yol Engeli Ekleme" --label "flutter-harita" --body "Sorumlu Serife Yasin. Normal, alternatif ve acil rota renkli cizimi, alt bilgi karti ve haritadan engel ekleme akisi. Teslim Gun 4."

gh issue create --title "[Elif] Gun 1-2 Ogrenci Yoklama ve Tek Tus Acil Durum Ekranlari" --label "flutter-ui" --body "Sorumlu Elif Yildirim. Gelmeyen ogrenci anahtar listesi, tasarruf bandi ve vaka secimli puanli hastane onerisi ekrani. Teslim Gun 2 aksam."

gh issue create --title "[Elif] Gun 3-4 Ne Olurdu Senaryo Ekrani ve Bildirim Gecmisi" --label "flutter-ui" --body "Sorumlu Elif Yildirim. Kriter agirlik kaydirma cubuklari, eski yeni rota kiyaslama kartlari ve veli okul bildirim listesi. Teslim Gun 4."

gh issue create --title "[Emrah] Gun 1-3 Gaziantep Koordinat Veri Seti ve Excel TOPSIS Dogrulama" --label "veri-ve-test" --body "Sorumlu Emrah Pekmezci. 1 okul, 12-15 durak ve 5-6 gercek hastane JSON verisi, 5 test senaryosu ve Excel el hesabi dogrulamasi. Teslim Gun 3."

gh issue create --title "[Emrah] Gun 6-7 Uctan Uca Test, KDS Raporu ve 8 Slaytlik Sunum" --label "veri-ve-test" --body "Sorumlu Emrah Pekmezci. 5 senaryonun uygulamada testi, ekran goruntuleri, KDS raporu ve kisa sunum slaytlarinin tamamlanmasi. Teslim Gun 7."

Write-Host "Tum GitHub yapisi ve 10 gorev karti basariyla olusturuldu."
